package com.omar.voxa.message;

import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.config.FeatureFlags;
import com.omar.voxa.image.ValidatedImage;
import com.omar.voxa.message.dto.ChatResponse;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

/**
 * {@code /assist} (spec 007 AC10-AC14): one endpoint that answers with text or an image.
 * <ul>
 *   <li>Flag off: exactly {@code /chat} (or {@code /chat/stream}); no classification call is made.</li>
 *   <li>Flag on: the owner-scoped lookup and replay first (404 before any AI call), then one classification. TEXT
 *       goes through the chat path of job 006, IMAGE through {@link ImageTurnService}. An image failure after the
 *       IMAGE decision fails the request like {@code /image}; it never falls back to text.</li>
 * </ul>
 * Logs carry the decision and ids only.
 */
@Service
public class AssistService {

    private static final Logger log = LoggerFactory.getLogger(AssistService.class);

    /** The {@code pending} event of a streamed IMAGE turn: the only routing information the client gets. */
    record Pending(String type) {
        static final Pending IMAGE = new Pending("IMAGE");
    }

    private final FeatureFlags featureFlags;
    private final ChatService chatService;
    private final ChatStreamService chatStreamService;
    private final ImageTurnService imageTurnService;
    private final IntentClassifier intentClassifier;

    public AssistService(FeatureFlags featureFlags, ChatService chatService, ChatStreamService chatStreamService,
            ImageTurnService imageTurnService, IntentClassifier intentClassifier) {
        this.featureFlags = featureFlags;
        this.chatService = chatService;
        this.chatStreamService = chatStreamService;
        this.imageTurnService = imageTurnService;
        this.intentClassifier = intentClassifier;
    }

    /** @param content already stripped and validated */
    public ChatResponse assist(UUID userId, UUID conversationId, String content, UUID clientMessageId) {
        if (!featureFlags.imageGenerationEnabled()) {
            return chatService.chat(userId, conversationId, content, clientMessageId);
        }
        ChatService.Turn turn = chatService.prepare(userId, conversationId, content, clientMessageId);
        if (turn.replay() != null) {
            return turn.replay();
        }
        Intent intent = intentClassifier.classify(content);
        log.info("Assist for conversation {}: {}", conversationId, intent);
        if (intent == Intent.IMAGE) {
            ValidatedImage image = imageTurnService.generate(conversationId, content);
            return imageTurnService.store(userId, conversationId, content, clientMessageId, image);
        }
        return chatService.answer(userId, conversationId, content, clientMessageId, turn);
    }

    /**
     * The streamed variant. Flag off: {@link ChatStreamService#stream} unchanged. Flag on: the classification runs on
     * the stream thread (the response starts at once and heartbeats keep it open); TEXT streams deltas as in job
     * 006, IMAGE sends one {@code pending} event, then {@code done} with the IMAGE message or {@code error}. The image
     * is generated and stored even when the client leaves or the deadline passes during the call (spec 007 AC28,
     * {@link ChatStreamService.Sink#paid}); a deleted conversation stores nothing.
     */
    public SseEmitter assistStream(UUID userId, UUID conversationId, String content, UUID clientMessageId) {
        if (!featureFlags.imageGenerationEnabled()) {
            return chatStreamService.stream(userId, conversationId, content, clientMessageId);
        }
        return chatStreamService.stream(userId, conversationId, content, clientMessageId, (history, sink) -> {
            Intent intent = intentClassifier.classify(content);
            log.info("Assist stream for conversation {}: {}", conversationId, intent);
            if (intent == Intent.IMAGE) {
                sink.event("pending", Pending.IMAGE);
                // Generated and stored on a detached thread: a client that leaves (or the deadline) stops only the
                // wait, so returning to the chat shows the paid image and a retry with the same clientMessageId
                // replays it instead of generating again.
                ChatResponse stored;
                try {
                    stored = sink.paid(() -> imageTurnService.store(userId, conversationId, content, clientMessageId,
                            imageTurnService.generate(conversationId, content)));
                } catch (ConversationNotFoundException ex) {
                    return () -> {
                        throw ex;
                    };
                }
                return () -> stored;
            }
            return chatStreamService.textReply(userId, conversationId, content, clientMessageId, history, sink);
        });
    }
}

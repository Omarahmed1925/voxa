package com.omar.voxa.message;

import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.config.FeatureFlags;
import com.omar.voxa.message.dto.ChatResponse;
import com.omar.voxa.usage.InFlightLimits;
import com.omar.voxa.usage.UsageService;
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
 *
 * <p>Daily limits (spec 008): the classification is free; the resolved intent consumes its own kind (IMAGE an image
 * unit, TEXT a chat unit). An IMAGE turn over its limit answers 429 DAILY_LIMIT_REACHED (kind IMAGE), never text.
 * Before the classification call, in both variants (round 2, security review): one of the user's reply slots (429
 * TOO_MANY_STREAMS, shared with /chat and the streams), then a request whose chat and image limits are both used up is
 * refused with a JSON 429 DAILY_LIMIT_REACHED (kind CHAT), so a user with nothing left cannot trigger paid
 * classifications. Otherwise the streamed variant decides after the response started, so an over-limit kind arrives
 * as an {@code error} event.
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
    private final UsageService usageService;

    public AssistService(FeatureFlags featureFlags, ChatService chatService, ChatStreamService chatStreamService,
            ImageTurnService imageTurnService, IntentClassifier intentClassifier, UsageService usageService) {
        this.featureFlags = featureFlags;
        this.chatService = chatService;
        this.chatStreamService = chatStreamService;
        this.imageTurnService = imageTurnService;
        this.intentClassifier = intentClassifier;
        this.usageService = usageService;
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
        InFlightLimits.Slot slot = chatService.acquireReply(userId);
        try {
            usageService.requireAnyLeft(userId);
            Intent intent = intentClassifier.classify(content);
            log.info("Assist for conversation {}: {}", conversationId, intent);
            if (intent == Intent.IMAGE) {
                ImageTurnService.Ticket ticket = imageTurnService.begin(userId);
                return imageTurnService.complete(ticket, userId, conversationId, content, clientMessageId);
            }
            return chatService.answer(userId, conversationId, content, clientMessageId, turn);
        } finally {
            slot.release();
        }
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
                // Slot and unit before the pending event: a refused turn is one error event.
                ImageTurnService.Ticket ticket = imageTurnService.begin(userId);
                try {
                    sink.event("pending", Pending.IMAGE);
                } catch (RuntimeException ex) {
                    ticket.close();
                    throw ex;
                }
                // Generated and stored on a detached thread: a client that leaves (or the deadline) stops only the
                // wait, so returning to the chat shows the paid image and a retry with the same clientMessageId
                // replays it instead of generating again. The ticket (slot and unit) ends with that work, so a retry
                // sent meanwhile gets IMAGE_IN_PROGRESS instead of paying for a second image.
                ChatResponse stored;
                try {
                    stored = sink.paid(() -> imageTurnService.complete(ticket, userId, conversationId, content,
                            clientMessageId), ticket::close);
                } catch (ConversationNotFoundException ex) {
                    return () -> {
                        throw ex;
                    };
                }
                return () -> new ChatService.Stored(stored, true);
            }
            sink.hold(chatStreamService.reserveChat(userId));
            return chatStreamService.textReply(userId, conversationId, content, clientMessageId, history, sink);
        }, () -> {
            // Before streaming (the reply slot is held): only a request that cannot succeed whatever the intent is
            // refused here.
            usageService.requireAnyLeft(userId);
            return null;
        });
    }
}

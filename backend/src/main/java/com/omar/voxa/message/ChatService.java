package com.omar.voxa.message;

import com.omar.voxa.ai.AiMessage;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.GeminiPersona;
import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.common.error.InvalidCursorException;
import com.omar.voxa.conversation.Conversation;
import com.omar.voxa.conversation.ConversationRepository;
import com.omar.voxa.conversation.ConversationRules;
import com.omar.voxa.conversation.dto.ConversationResponse;
import com.omar.voxa.message.dto.ChatResponse;
import com.omar.voxa.message.dto.MessagePageResponse;
import com.omar.voxa.message.dto.MessageResponse;
import java.time.Clock;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.data.domain.PageRequest;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * Chat: history paging and send. The user id always comes from the access token; every read starts with the
 * owner-scoped conversation lookup. Logs carry ids, roles, counts and durations only, never content.
 *
 * <p>Send runs in three steps so no DB connection is held while the AI provider is called (up to ~61 s worst
 * case: 30 s read timeout, 0.5 s backoff, one retry): (1) a short read-only transaction loads the context,
 * (2) the provider is called outside any transaction, (3) one write transaction stores both messages, bumps the
 * conversation and sets the auto-title. If (2) fails nothing is written, so a client retry never duplicates the
 * user message. With a client message id (V5) a retry after a lost response returns the stored turn instead of
 * writing it twice. {@link ChatStreamService} reuses steps 1 and 3 around a streamed step 2.
 */
@Service
public class ChatService {

    private static final Logger log = LoggerFactory.getLogger(ChatService.class);

    private final ConversationRepository conversationRepository;
    private final MessageRepository messageRepository;
    private final AiProvider aiProvider;
    private final Clock clock;
    private final TransactionTemplate readTx;
    private final TransactionTemplate writeTx;

    public ChatService(ConversationRepository conversationRepository, MessageRepository messageRepository,
            AiProvider aiProvider, Clock clock, PlatformTransactionManager transactionManager) {
        this.conversationRepository = conversationRepository;
        this.messageRepository = messageRepository;
        this.aiProvider = aiProvider;
        this.clock = clock;
        this.readTx = new TransactionTemplate(transactionManager);
        this.readTx.setReadOnly(true);
        this.writeTx = new TransactionTemplate(transactionManager);
    }

    /** Keyset page, newest page first, items chronological within the page. */
    public MessagePageResponse messages(UUID userId, UUID conversationId, UUID before, int size) {
        return readTx.execute(status -> {
            requireConversation(userId, conversationId);
            PageRequest limit = PageRequest.of(0, size + 1);
            List<Message> rows;
            if (before == null) {
                rows = messageRepository.findLatest(conversationId, limit);
            } else {
                Message cursor = messageRepository.findByIdAndConversationId(before, conversationId)
                        .orElseThrow(InvalidCursorException::new);
                rows = messageRepository.findBefore(conversationId, cursor.getCreatedAt(), cursor.getId(), limit);
            }
            boolean hasMore = rows.size() > size;
            List<MessageResponse> items = new ArrayList<>(rows.subList(0, Math.min(size, rows.size())).stream()
                    .map(MessageResponse::from).toList());
            Collections.reverse(items);
            return new MessagePageResponse(items, size, hasMore);
        });
    }

    /** A send without a client id (older clients). */
    public ChatResponse chat(UUID userId, UUID conversationId, String content) {
        return chat(userId, conversationId, content, null);
    }

    /**
     * @param content         already stripped and validated
     * @param clientMessageId the client's id of this send, or {@code null}; a completed send with the same id is
     *                        returned as stored, without calling the provider
     */
    public ChatResponse chat(UUID userId, UUID conversationId, String content, UUID clientMessageId) {
        // Step 1: short read-only transaction.
        Turn turn = prepare(userId, conversationId, content, clientMessageId);
        if (turn.replay() != null) {
            return turn.replay();
        }

        // Step 2: no transaction, no connection held.
        long started = System.nanoTime();
        String reply = aiProvider.chat(GeminiPersona.CHAT, turn.history());
        long tookMs = (System.nanoTime() - started) / 1_000_000;
        log.info("AI reply for conversation {}: {} context messages, {} ms", conversationId, turn.history().size(),
                tookMs);

        // Step 3: one write transaction.
        return store(userId, conversationId, content, clientMessageId, reply);
    }

    /**
     * Step 1 of a send, shared by {@link #chat} and {@link ChatStreamService}: either the stored exchange of an
     * earlier send with the same client id, or the context window for the provider.
     */
    record Turn(List<AiMessage> history, ChatResponse replay) {
    }

    /**
     * Step 1: one short read-only transaction. Owner-scoped lookup first (unknown and foreign ids are the same
     * {@link ConversationNotFoundException}), then the replay check, then the context window.
     */
    Turn prepare(UUID userId, UUID conversationId, String content, UUID clientMessageId) {
        return readTx.execute(status -> {
            Conversation conversation = requireConversation(userId, conversationId);
            if (clientMessageId != null) {
                ChatResponse replay = storedExchange(conversationId, conversation, clientMessageId);
                if (replay != null) {
                    log.info("Chat replayed for conversation {}: message {}", conversationId,
                            replay.userMessage().id());
                    return new Turn(null, replay);
                }
            }
            List<Message> latest = messageRepository.findLatest(conversationId,
                    PageRequest.of(0, MessageRules.CONTEXT_WINDOW - 1));
            return new Turn(contextWindow(latest, content), null);
        });
    }

    /**
     * Step 3: one write transaction storing both messages, the bump and the auto-title. A concurrent send with the
     * same client id that committed first trips the unique index; its stored exchange is returned instead.
     *
     * @param reply the provider's whole reply, not blank; truncated to the stored limit
     * @throws ConversationNotFoundException the conversation was deleted meanwhile (nothing is written)
     */
    ChatResponse store(UUID userId, UUID conversationId, String content, UUID clientMessageId, String reply) {
        try {
            return writeTx.execute(status -> write(userId, conversationId, content, clientMessageId, reply));
        } catch (DataIntegrityViolationException ex) {
            if (clientMessageId == null) {
                throw ex;
            }
            ChatResponse stored = readTx.execute(status -> storedExchange(conversationId,
                    requireConversation(userId, conversationId), clientMessageId));
            if (stored == null) {
                throw ex;
            }
            log.info("Chat replayed for conversation {} after a concurrent duplicate send", conversationId);
            return stored;
        }
    }

    private ChatResponse write(UUID userId, UUID conversationId, String content, UUID clientMessageId,
            String reply) {
        Instant userAt = now();
        Instant assistantAt = now();
        if (!assistantAt.isAfter(userAt)) {
            assistantAt = userAt.plus(1, ChronoUnit.MICROS);
        }
        if (conversationRepository.touchAndAutoTitle(conversationId, userId, assistantAt,
                ConversationRules.DEFAULT_TITLE, autoTitle(content)) == 0) {
            // Deleted while the provider answered.
            throw new ConversationNotFoundException();
        }
        Message user = messageRepository.save(new Message(conversationId, MessageRole.USER, content, userAt,
                clientMessageId));
        Message assistant = messageRepository.save(new Message(conversationId, MessageRole.ASSISTANT,
                truncate(reply, MessageRules.STORED_MAX_CODE_POINTS), assistantAt));
        messageRepository.flush();
        // Read back after the conditional update: the title may have been set here or renamed concurrently.
        Conversation conversation = conversationRepository.findByIdAndUserId(conversationId, userId)
                .orElseThrow(ConversationNotFoundException::new);
        log.info("Chat stored for conversation {}: messages {} and {}", conversationId, user.getId(),
                assistant.getId());
        return new ChatResponse(MessageResponse.from(user), MessageResponse.from(assistant),
                ConversationResponse.from(conversation));
    }

    /** The completed exchange of an earlier send with this client id, or {@code null}. Inside a transaction. */
    private ChatResponse storedExchange(UUID conversationId, Conversation conversation, UUID clientMessageId) {
        Message user = messageRepository.findByConversationIdAndClientMessageId(conversationId, clientMessageId)
                .orElse(null);
        if (user == null) {
            return null;
        }
        List<Message> next = messageRepository.findNextByRole(conversationId, MessageRole.ASSISTANT,
                user.getCreatedAt(), user.getId(), PageRequest.of(0, 1));
        if (next.isEmpty()) {
            return null;
        }
        return new ChatResponse(MessageResponse.from(user), MessageResponse.from(next.get(0)),
                ConversationResponse.from(conversation));
    }

    /**
     * The latest stored text messages (newest first in {@code latestNewestFirst}) plus the new user message,
     * chronological, at most {@link MessageRules#CONTEXT_WINDOW}, starting with a user message.
     */
    static List<AiMessage> contextWindow(List<Message> latestNewestFirst, String newUserText) {
        List<AiMessage> window = new ArrayList<>();
        for (int i = latestNewestFirst.size() - 1; i >= 0; i--) {
            Message message = latestNewestFirst.get(i);
            if (message.getType() != MessageType.TEXT) {
                continue;
            }
            AiMessage.Role role = message.getRole() == MessageRole.USER ? AiMessage.Role.USER : AiMessage.Role.ASSISTANT;
            window.add(new AiMessage(role, message.getContent()));
        }
        window.add(new AiMessage(AiMessage.Role.USER, newUserText));
        while (window.size() > MessageRules.CONTEXT_WINDOW) {
            window.remove(0);
        }
        while (window.get(0).role() != AiMessage.Role.USER) {
            window.remove(0);
        }
        return List.copyOf(window);
    }

    /**
     * Invisible format characters (Unicode Cf: bidi overrides such as U+202E, zero-width space, BOM, tag
     * characters) except ZWNJ U+200C and ZWJ U+200D, which emoji sequences and some scripts need.
     */
    private static final String INVISIBLE_FORMAT = "[\\p{Cf}&&[^\\u200C\\u200D]]";

    /**
     * Strip, collapse whitespace, remove control and invisible format characters (except ZWJ/ZWNJ), at most 100
     * code points.
     */
    static String autoTitle(String content) {
        String cleaned = content.replaceAll(INVISIBLE_FORMAT, "").replaceAll("\\p{Cc}", " ")
                .replaceAll("\\s+", " ").strip();
        String title = truncate(cleaned, ConversationRules.TITLE_MAX_CODE_POINTS).strip();
        return title.isEmpty() ? ConversationRules.DEFAULT_TITLE : title;
    }

    static String truncate(String text, int maxCodePoints) {
        if (text.codePointCount(0, text.length()) <= maxCodePoints) {
            return text;
        }
        return text.substring(0, text.offsetByCodePoints(0, maxCodePoints));
    }

    private Conversation requireConversation(UUID userId, UUID conversationId) {
        return conversationRepository.findByIdAndUserId(conversationId, userId)
                .orElseThrow(ConversationNotFoundException::new);
    }

    private Instant now() {
        return Instant.now(clock).truncatedTo(ChronoUnit.MICROS);
    }
}

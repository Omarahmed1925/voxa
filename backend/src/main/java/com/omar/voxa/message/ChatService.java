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
import com.omar.voxa.report.ReportedContent;
import com.omar.voxa.usage.InFlightLimits;
import com.omar.voxa.usage.UsageKind;
import com.omar.voxa.usage.UsageService;
import java.time.Clock;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.ArrayList;
import java.util.Collections;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.function.Consumer;
import java.util.function.Function;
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
 *
 * <p>Stage 8, after step 1 (so a replay is free, even at the limit): one of the user's reply slots
 * ({@link InFlightLimits#acquireReply}, 429 TOO_MANY_STREAMS), then one chat unit. The unit is kept once the provider
 * answered and step 3 returned, also when a concurrent duplicate send had written the turn first (that answer was paid
 * for too); it is given back when the provider failed or the conversation was deleted ({@link UsageService}).
 */
@Service
public class ChatService {

    private static final Logger log = LoggerFactory.getLogger(ChatService.class);

    private final ConversationRepository conversationRepository;
    private final MessageRepository messageRepository;
    private final AiProvider aiProvider;
    private final UsageService usageService;
    private final InFlightLimits inFlightLimits;
    private final ReportedContent reportedContent;
    private final Clock clock;
    private final TransactionTemplate readTx;
    private final TransactionTemplate writeTx;

    public ChatService(ConversationRepository conversationRepository, MessageRepository messageRepository,
            AiProvider aiProvider, UsageService usageService, InFlightLimits inFlightLimits,
            ReportedContent reportedContent, Clock clock, PlatformTransactionManager transactionManager) {
        this.conversationRepository = conversationRepository;
        this.messageRepository = messageRepository;
        this.aiProvider = aiProvider;
        this.usageService = usageService;
        this.inFlightLimits = inFlightLimits;
        this.reportedContent = reportedContent;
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
            List<Message> page = rows.subList(0, Math.min(size, rows.size()));
            Set<UUID> reported = reportedContent.reportedMessages(userId, assistantIds(page));
            List<MessageResponse> items = new ArrayList<>(page.stream()
                    .map(message -> MessageResponse.from(message, reported.contains(message.getId()))).toList());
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
        InFlightLimits.Slot slot = acquireReply(userId);
        try {
            return answer(userId, conversationId, content, clientMessageId, turn);
        } finally {
            slot.release();
        }
    }

    /**
     * One of the user's reply slots (shared by every AI text call, streamed or not).
     *
     * @throws com.omar.voxa.common.error.TooManyStreamsException the user already runs the maximum
     */
    InFlightLimits.Slot acquireReply(UUID userId) {
        return inFlightLimits.acquireReply(userId);
    }

    /**
     * Steps 2 and 3 of a prepared turn that is not a replay (also the TEXT branch of /assist), metered: one chat unit
     * is reserved first and kept once step 3 returned (written, or the duplicate twin's turn returned). The caller
     * holds a reply slot.
     *
     * @throws com.omar.voxa.common.error.DailyLimitReachedException before any AI call or write
     */
    ChatResponse answer(UUID userId, UUID conversationId, String content, UUID clientMessageId, Turn turn) {
        UsageService.Reservation reservation = usageService.reserve(userId, UsageKind.CHAT);
        try {
            // Step 2: no transaction, no connection held.
            long started = System.nanoTime();
            String reply = aiProvider.chat(GeminiPersona.CHAT, turn.history());
            long tookMs = (System.nanoTime() - started) / 1_000_000;
            log.info("AI reply for conversation {}: {} context messages, {} ms", conversationId,
                    turn.history().size(), tookMs);

            // Step 3: one write transaction.
            Stored stored = store(userId, conversationId, content, clientMessageId, reply);
            if (reservation != null) {
                // The provider answered: paid, even when a duplicate twin wrote first and its turn is returned.
                reservation.keep();
            }
            return stored.response();
        } finally {
            usageService.settle(reservation);
        }
    }

    /**
     * The result of step 3. {@code written} is false when a concurrent send with the same client id had already
     * written the turn and its exchange is returned instead (this reply is discarded; its unit still counts, because
     * the provider call was paid for).
     */
    record Stored(ChatResponse response, boolean written) {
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
            Set<UUID> reported = reportedContent.reportedMessages(userId, assistantIds(latest));
            return new Turn(contextWindow(latest, reported, content), null);
        });
    }

    /**
     * Step 3: one write transaction storing both messages, the bump and the auto-title. A concurrent send with the
     * same client id that committed first trips the unique index; its stored exchange is returned instead.
     *
     * @param reply the provider's whole reply, not blank; truncated to the stored limit
     * @throws ConversationNotFoundException the conversation was deleted meanwhile (nothing is written)
     */
    Stored store(UUID userId, UUID conversationId, String content, UUID clientMessageId, String reply) {
        try {
            return new Stored(writeTx.execute(status -> write(userId, conversationId, content, clientMessageId,
                    at -> new Message(conversationId, MessageRole.ASSISTANT,
                            truncate(reply, MessageRules.STORED_MAX_CODE_POINTS), at), assistant -> {
                    })), true);
        } catch (DataIntegrityViolationException ex) {
            return new Stored(replayAfterDuplicate(userId, conversationId, clientMessageId, ex), false);
        }
    }

    /**
     * Step 3 of an image turn (stage 7): the user message, the assistant IMAGE message ({@code content} = prompt,
     * {@code image_url} = {@code imageUrl}), the bump and the auto-title, plus {@code inTransaction} (the images row)
     * in the same write transaction. A concurrent duplicate send returns the stored exchange instead; the caller
     * compares its URL with its own to clean up the unused file.
     *
     * @throws ConversationNotFoundException the conversation was deleted meanwhile (nothing is written)
     */
    Stored storeImage(UUID userId, UUID conversationId, String prompt, UUID clientMessageId, String imageUrl,
            Consumer<Message> inTransaction) {
        try {
            return new Stored(writeTx.execute(status -> write(userId, conversationId, prompt, clientMessageId,
                    at -> Message.image(conversationId, prompt, imageUrl, at), inTransaction)), true);
        } catch (DataIntegrityViolationException ex) {
            return new Stored(replayAfterDuplicate(userId, conversationId, clientMessageId, ex), false);
        }
    }

    private ChatResponse replayAfterDuplicate(UUID userId, UUID conversationId, UUID clientMessageId,
            DataIntegrityViolationException ex) {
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

    private ChatResponse write(UUID userId, UUID conversationId, String content, UUID clientMessageId,
            Function<Instant, Message> assistantAt, Consumer<Message> inTransaction) {
        Instant userAt = now();
        Instant assistantTime = now();
        if (!assistantTime.isAfter(userAt)) {
            assistantTime = userAt.plus(1, ChronoUnit.MICROS);
        }
        if (conversationRepository.touchAndAutoTitle(conversationId, userId, assistantTime,
                ConversationRules.DEFAULT_TITLE, autoTitle(content)) == 0) {
            // Deleted while the provider answered.
            throw new ConversationNotFoundException();
        }
        Message user = messageRepository.save(new Message(conversationId, MessageRole.USER, content, userAt,
                clientMessageId));
        Message assistant = messageRepository.save(assistantAt.apply(assistantTime));
        messageRepository.flush();
        inTransaction.accept(assistant);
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
     * The latest stored messages (newest first in {@code latestNewestFirst}) plus the new user message,
     * chronological, at most {@link MessageRules#CONTEXT_WINDOW}, starting with a user message. An IMAGE message
     * becomes the text {@code [image: <prompt>]}: image bytes are never sent as context (spec 007 AC16).
     */
    static List<AiMessage> contextWindow(List<Message> latestNewestFirst, String newUserText) {
        return contextWindow(latestNewestFirst, Set.of(), newUserText);
    }

    /**
     * As {@link #contextWindow(List, String)}; an assistant message the user reported (spec 010) is replaced by
     * {@link #REPORTED_CONTEXT}, so its content never steers a later answer while the turn order stays intact.
     */
    static List<AiMessage> contextWindow(List<Message> latestNewestFirst, Set<UUID> reported, String newUserText) {
        List<AiMessage> window = new ArrayList<>();
        for (int i = latestNewestFirst.size() - 1; i >= 0; i--) {
            Message message = latestNewestFirst.get(i);
            AiMessage.Role role = message.getRole() == MessageRole.USER ? AiMessage.Role.USER : AiMessage.Role.ASSISTANT;
            String text = message.getId() != null && reported.contains(message.getId()) ? REPORTED_CONTEXT
                    : message.getType() == MessageType.IMAGE ? imageContext(message.getContent())
                    : message.getContent();
            window.add(new AiMessage(role, text));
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

    /** What the AI sees instead of a reply the user reported. */
    static final String REPORTED_CONTEXT = "[This earlier reply was reported by the user as inappropriate and is "
            + "hidden. Do not repeat or build on it.]";

    private static List<UUID> assistantIds(List<Message> messages) {
        return messages.stream().filter(message -> message.getRole() == MessageRole.ASSISTANT).map(Message::getId)
                .toList();
    }

    static String imageContext(String prompt) {
        return "[image: " + prompt + "]";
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

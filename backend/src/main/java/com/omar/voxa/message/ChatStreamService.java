package com.omar.voxa.message;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.omar.voxa.ai.AiMessage;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.AiProviderBusyException;
import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.ai.AiProviderException;
import com.omar.voxa.ai.GeminiPersona;
import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.common.error.ErrorCode;
import com.omar.voxa.message.dto.ChatResponse;
import java.io.IOException;
import java.time.Duration;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.FutureTask;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.atomic.AtomicReference;
import java.util.concurrent.locks.ReentrantLock;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.MediaType;
import org.springframework.stereotype.Service;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

/**
 * {@code POST .../chat/stream}: the three steps of {@link ChatService#chat} with step 2 streamed (spec 006).
 * <ol>
 *   <li>On the request thread: {@link ChatService#prepare} (owner-scoped lookup, replay, context window) in a
 *       short read-only transaction. Its failures (404) are ordinary JSON errors: nothing is streamed yet.</li>
 *   <li>On a {@link ChatStreamWorkers} thread, outside any transaction: {@link AiProvider#stream}; each chunk is
 *       sent as a {@code delta} event. A full pool answers 503 AI_PROVIDER_BUSY before streaming.</li>
 *   <li>On the same worker thread (never a Netty event loop): {@link ChatService#store} in one write transaction,
 *       then {@code done}, then the stream closes.</li>
 * </ol>
 * Persistence (AC6): only a complete reply is written. A provider failure (before or mid-stream), an empty or
 * blocked answer, the deadline, a client disconnect or a deleted conversation write nothing. Exactly one
 * terminal event ({@code done} or {@code error}) is sent, unless the client is gone or the conversation was deleted
 * (the stream just closes). A failed send means the client is gone: no more events and no {@code complete()}, the
 * container completes the request.
 *
 * <p>Logs carry ids, counts, durations and fixed reason labels only: never deltas, the reply, the prompt or
 * exception messages.
 */
@Service
public class ChatStreamService {

    private static final Logger log = LoggerFactory.getLogger(ChatStreamService.class);

    /** Retry hint when every stream thread is busy: streams are short, a few seconds usually frees one. */
    static final Duration SATURATED_RETRY_AFTER = Duration.ofSeconds(5);

    private final ChatService chatService;
    private final AiProvider aiProvider;
    private final ChatStreamWorkers workers;
    private final ChatStreamProperties properties;

    public ChatStreamService(ChatService chatService, AiProvider aiProvider, ChatStreamWorkers workers,
            ChatStreamProperties properties) {
        this.chatService = chatService;
        this.aiProvider = aiProvider;
        this.workers = workers;
        this.properties = properties;
    }

    /** {@code delta} event data. */
    record Delta(String text) {
        @Override
        public String toString() {
            return "Delta[****]";
        }
    }

    /** {@code error} event data: the same code and message as the non-streaming error body. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    record StreamError(String code, String message, Long retryAfterSeconds) {

        static StreamError of(AiProviderException ex) {
            ErrorCode code = ex.errorCode();
            Long hint = ex instanceof AiProviderBusyException busy && busy.hintSeconds().isPresent()
                    ? busy.hintSeconds().getAsLong() : null;
            return new StreamError(code.name(), code.defaultMessage(), hint);
        }
    }

    /**
     * Step 1 runs here, on the request thread; steps 2 and 3 on a stream thread.
     *
     * @param content already stripped and validated
     * @throws ConversationNotFoundException unknown or foreign conversation (before anything is streamed)
     * @throws AiProviderBusyException       every stream thread is busy (before anything is streamed)
     */
    public SseEmitter stream(UUID userId, UUID conversationId, String content, UUID clientMessageId) {
        ChatService.Turn turn = chatService.prepare(userId, conversationId, content, clientMessageId);
        SseEmitter emitter = new SseEmitter(properties.sseTimeout().toMillis());
        if (turn.replay() != null) {
            // Sent before the response starts: Spring buffers it, so there is no I/O on this thread.
            sendTerminal(emitter, "done", turn.replay());
            return emitter;
        }
        Session session = new Session(emitter, userId, conversationId, content, clientMessageId, turn.history());
        session.start();
        return emitter;
    }

    private static void sendTerminal(SseEmitter emitter, String name, Object data) {
        try {
            emitter.send(SseEmitter.event().name(name).data(data, MediaType.APPLICATION_JSON));
            emitter.complete();
        } catch (IOException | IllegalStateException ex) {
            // Client gone: the container completes the request.
        }
    }

    /** Thrown into the provider from {@code onDelta} when the stream must stop (client gone, deadline). */
    private static final class StreamStopped extends RuntimeException {
        StreamStopped() {
            super(null, null, false, false);
        }
    }

    private enum State {
        /** Provider running; deltas flow. */
        STREAMING,
        /** The worker owns the end: store and {@code done}, or {@code error}. */
        FINISHING,
        /** Client gone, deadline or SSE timeout: the worker writes nothing. */
        CANCELLED
    }

    /** One stream. Every send happens under {@link #lock}, so events never interleave or follow the end. */
    private final class Session {

        private final SseEmitter emitter;
        private final UUID userId;
        private final UUID conversationId;
        private final String content;
        private final UUID clientMessageId;
        private final List<AiMessage> history;
        private final AtomicReference<State> state = new AtomicReference<>(State.STREAMING);
        private final ReentrantLock lock = new ReentrantLock();
        private final FutureTask<Void> task = new FutureTask<>(this::run, null);
        private volatile ScheduledFuture<?> heartbeat;
        private volatile ScheduledFuture<?> deadline;
        private int deltas;

        Session(SseEmitter emitter, UUID userId, UUID conversationId, String content, UUID clientMessageId,
                List<AiMessage> history) {
            this.emitter = emitter;
            this.userId = userId;
            this.conversationId = conversationId;
            this.content = content;
            this.clientMessageId = clientMessageId;
            this.history = history;
        }

        void start() {
            // Registered before the task can run, so no end is missed.
            emitter.onTimeout(() -> {
                if (cancel()) {
                    log.warn("Chat stream for conversation {} hit the SSE timeout", conversationId);
                }
                emitter.complete();
            });
            emitter.onError(error -> {
                if (cancel()) {
                    log.info("Chat stream for conversation {}: client disconnected", conversationId);
                }
            });
            emitter.onCompletion(() -> {
                if (cancel()) {
                    log.info("Chat stream for conversation {}: closed before the end", conversationId);
                }
            });
            // Timers first: a task that ends at once still finds them to cancel.
            heartbeat = workers.every(properties.heartbeat(), this::heartbeat);
            deadline = workers.after(properties.deadline(), this::deadlineReached);
            try {
                workers.start(task);
            } catch (RejectedExecutionException ex) {
                state.set(State.CANCELLED);
                stopTimers();
                log.warn("Chat stream rejected for conversation {}: all stream threads busy", conversationId);
                throw new AiProviderBusyException(SATURATED_RETRY_AFTER);
            }
        }

        /** Step 2 and 3, on a stream thread. */
        private void run() {
            long started = System.nanoTime();
            String reply;
            try {
                reply = aiProvider.stream(GeminiPersona.CHAT, history, this::onDelta);
            } catch (StreamStopped ex) {
                return;
            } catch (AiProviderException ex) {
                fail(ex);
                return;
            } catch (RuntimeException ex) {
                if (state.get() == State.STREAMING) {
                    // Type only: an unexpected exception's message could carry anything.
                    log.error("Chat stream for conversation {} failed: {}", conversationId,
                            ex.getClass().getSimpleName());
                    fail(new AiProviderErrorException("unexpected"));
                }
                return;
            }
            if (reply == null || reply.isBlank()) {
                // The contract says never blank; a provider that breaks it still writes nothing.
                fail(new AiProviderErrorException("empty_reply"));
                return;
            }
            if (!state.compareAndSet(State.STREAMING, State.FINISHING)) {
                return;
            }
            stopTimers();
            long tookMs = (System.nanoTime() - started) / 1_000_000;
            log.info("AI stream for conversation {}: {} context messages, {} deltas, {} ms", conversationId,
                    history.size(), deltas, tookMs);
            ChatResponse response;
            try {
                response = chatService.store(userId, conversationId, content, clientMessageId, reply);
            } catch (ConversationNotFoundException ex) {
                log.info("Conversation {} was deleted during the stream; nothing stored", conversationId);
                completeQuietly();
                return;
            } catch (RuntimeException ex) {
                log.error("Chat stream for conversation {}: storing failed: {}", conversationId,
                        ex.getClass().getSimpleName());
                completeQuietly();
                return;
            }
            lock.lock();
            try {
                sendTerminal(emitter, "done", response);
            } finally {
                lock.unlock();
            }
        }

        private void onDelta(String text) {
            lock.lock();
            try {
                if (state.get() != State.STREAMING) {
                    throw new StreamStopped();
                }
                emitter.send(SseEmitter.event().name("delta").data(new Delta(text), MediaType.APPLICATION_JSON));
                deltas++;
            } catch (IOException | IllegalStateException ex) {
                // The write failed: the client is gone. Stop the provider (this thread) and send nothing more.
                if (cancel(false)) {
                    log.info("Chat stream for conversation {}: client disconnected after {} deltas", conversationId,
                            deltas);
                }
                throw new StreamStopped();
            } finally {
                lock.unlock();
            }
        }

        private void fail(AiProviderException ex) {
            lock.lock();
            try {
                if (!state.compareAndSet(State.STREAMING, State.FINISHING)) {
                    return;
                }
                stopTimers();
                if (ex instanceof AiProviderErrorException error) {
                    log.warn("AI stream error for conversation {} after {} deltas: {}", conversationId, deltas,
                            error.reason());
                } else {
                    log.warn("AI provider busy for conversation {} (stream)", conversationId);
                }
                sendTerminal(emitter, "error", StreamError.of(ex));
            } finally {
                lock.unlock();
            }
        }

        private void heartbeat() {
            lock.lock();
            try {
                if (state.get() != State.STREAMING) {
                    return;
                }
                emitter.send(SseEmitter.event().comment("keepalive"));
            } catch (IOException | IllegalStateException ex) {
                if (cancel()) {
                    log.info("Chat stream for conversation {}: client disconnected (heartbeat)", conversationId);
                }
            } finally {
                lock.unlock();
            }
        }

        private void deadlineReached() {
            lock.lock();
            try {
                if (!cancel()) {
                    return;
                }
                log.warn("AI stream error for conversation {} after {} deltas: deadline", conversationId, deltas);
                sendTerminal(emitter, "error", StreamError.of(new AiProviderErrorException("deadline")));
            } finally {
                lock.unlock();
            }
        }

        /** STREAMING -> CANCELLED from another thread: interrupts the provider call. */
        private boolean cancel() {
            return cancel(true);
        }

        /**
         * STREAMING -> CANCELLED. @param interrupt whether to interrupt the stream thread (not when called on it)
         *
         * @return whether this call cancelled the stream
         */
        private boolean cancel(boolean interrupt) {
            if (!state.compareAndSet(State.STREAMING, State.CANCELLED)) {
                return false;
            }
            stopTimers();
            task.cancel(interrupt);
            return true;
        }

        private void stopTimers() {
            ScheduledFuture<?> beat = heartbeat;
            if (beat != null) {
                beat.cancel(false);
            }
            ScheduledFuture<?> end = deadline;
            if (end != null) {
                end.cancel(false);
            }
        }

        private void completeQuietly() {
            lock.lock();
            try {
                emitter.complete();
            } catch (IllegalStateException ex) {
                // Already completed by the container.
            } finally {
                lock.unlock();
            }
        }
    }
}

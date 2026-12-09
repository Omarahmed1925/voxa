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
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.FutureTask;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.atomic.AtomicReference;
import java.util.concurrent.locks.ReentrantLock;
import java.util.function.Supplier;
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
        return stream(userId, conversationId, content, clientMessageId,
                (history, sink) -> textReply(userId, conversationId, content, clientMessageId, history, sink),
                properties.sseTimeout());
    }

    /**
     * The same three steps with another step 2 ({@code /assist/stream}, stage 7): {@code producer} runs on the stream
     * thread and returns the store step, which runs only if the stream is still open when it returns.
     */
    SseEmitter stream(UUID userId, UUID conversationId, String content, UUID clientMessageId, Producer producer) {
        return stream(userId, conversationId, content, clientMessageId, producer, properties.assistSseTimeout());
    }

    private SseEmitter stream(UUID userId, UUID conversationId, String content, UUID clientMessageId,
            Producer producer, Duration sseTimeout) {
        ChatService.Turn turn = chatService.prepare(userId, conversationId, content, clientMessageId);
        SseEmitter emitter = new SseEmitter(sseTimeout.toMillis());
        if (turn.replay() != null) {
            // Sent before the response starts: Spring buffers it, so there is no I/O on this thread.
            sendTerminal(emitter, "done", turn.replay());
            return emitter;
        }
        Session session = new Session(emitter, conversationId, turn.history(), producer);
        session.start();
        return emitter;
    }

    /** Step 2 of a text turn: the streamed reply; step 3 stores it. */
    Outcome textReply(UUID userId, UUID conversationId, String content, UUID clientMessageId,
            List<AiMessage> history, Sink sink) {
        String reply = aiProvider.stream(GeminiPersona.CHAT, history, sink::delta);
        if (reply == null || reply.isBlank()) {
            // The contract says never blank; a provider that breaks it still writes nothing.
            throw new AiProviderErrorException("empty_reply");
        }
        return () -> chatService.store(userId, conversationId, content, clientMessageId, reply);
    }

    /** Where step 2 sends what it has before the end. Both throw when the stream is over (client gone, deadline). */
    interface Sink {
        /** A {@code delta} event (never empty text). */
        void delta(String text);

        /** Another named event with JSON data (e.g. {@code pending} of /assist). */
        void event(String name, Object data);

        /**
         * Paid work that must outlive the stream (spec 007 AC28: generate and store an image). It runs on a
         * detached thread and the stream gets the longer {@code image-deadline}; this call only waits for it. A client
         * disconnect or the deadline ends the wait (and the stream), never the work, which still stores its result.
         *
         * @throws AiProviderBusyException every paid-work thread is busy (nothing started)
         */
        <T> T paid(Supplier<T> work);
    }

    /** Step 3, prepared by step 2: writes the turn and returns the {@code done} data. */
    @FunctionalInterface
    interface Outcome {
        ChatResponse store();
    }

    /** Step 2 on the stream thread, outside any transaction. */
    @FunctionalInterface
    interface Producer {
        Outcome produce(List<AiMessage> history, Sink sink);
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
        private final UUID conversationId;
        private final List<AiMessage> history;
        private final Producer producer;
        private final AtomicReference<State> state = new AtomicReference<>(State.STREAMING);
        private final ReentrantLock lock = new ReentrantLock();
        private final FutureTask<Void> task = new FutureTask<>(this::run, null);
        private volatile ScheduledFuture<?> heartbeat;
        private volatile ScheduledFuture<?> deadline;
        /** Bumped under the lock when the deadline moves, so a timer for the old deadline does nothing. */
        private int deadlineGeneration;
        private long startedNanos;
        private int deltas;

        Session(SseEmitter emitter, UUID conversationId, List<AiMessage> history, Producer producer) {
            this.emitter = emitter;
            this.conversationId = conversationId;
            this.history = history;
            this.producer = producer;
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
            startedNanos = System.nanoTime();
            deadline = workers.after(properties.deadline(), () -> deadlineReached(0));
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
            Outcome outcome;
            try {
                outcome = producer.produce(history, new Sink() {
                    @Override
                    public void delta(String text) {
                        onDelta(text);
                    }

                    @Override
                    public void event(String name, Object data) {
                        send(name, data);
                    }

                    @Override
                    public <T> T paid(Supplier<T> work) {
                        return awaitPaid(work);
                    }
                });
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
            if (outcome == null) {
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
                response = outcome.store();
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

        /** On the stream thread: moves the deadline, starts {@code work} detached and waits for it. */
        private <T> T awaitPaid(Supplier<T> work) {
            extendDeadline(properties.imageDeadline());
            CompletableFuture<T> result;
            try {
                result = workers.detached(work);
            } catch (RejectedExecutionException ex) {
                log.warn("Paid turn rejected for conversation {}: all paid-work threads busy", conversationId);
                throw new AiProviderBusyException(SATURATED_RETRY_AFTER);
            }
            result.whenComplete((value, failure) -> {
                if (failure != null && state.get() == State.CANCELLED) {
                    // Nobody waits any more: the failure is logged here (type only, like run()).
                    Throwable cause = failure.getCause() != null ? failure.getCause() : failure;
                    log.warn("Paid work for conversation {} failed after the stream ended: {}", conversationId,
                            cause.getClass().getSimpleName());
                }
            });
            try {
                return result.get();
            } catch (InterruptedException ex) {
                // Client gone or deadline: stop waiting; the work goes on and stores its result.
                log.info("Chat stream for conversation {} ended during paid work; its result is still stored",
                        conversationId);
                throw new StreamStopped();
            } catch (ExecutionException ex) {
                if (ex.getCause() instanceof RuntimeException cause) {
                    throw cause;
                }
                throw new AiProviderErrorException("unexpected");
            }
        }

        /** Moves the deadline to {@code total} after the start (only later, never earlier) while streaming. */
        private void extendDeadline(Duration total) {
            lock.lock();
            try {
                if (state.get() != State.STREAMING) {
                    throw new StreamStopped();
                }
                if (total.compareTo(properties.deadline()) <= 0) {
                    return;
                }
                long remainingNanos = total.toNanos() - (System.nanoTime() - startedNanos);
                int generation = ++deadlineGeneration;
                ScheduledFuture<?> previous = deadline;
                deadline = workers.after(Duration.ofNanos(Math.max(0, remainingNanos)),
                        () -> deadlineReached(generation));
                if (previous != null) {
                    previous.cancel(false);
                }
            } finally {
                lock.unlock();
            }
        }

        private void onDelta(String text) {
            send("delta", new Delta(text));
        }

        /** On the stream thread: one event, or {@link StreamStopped} when the stream is over. */
        private void send(String name, Object data) {
            lock.lock();
            try {
                if (state.get() != State.STREAMING) {
                    throw new StreamStopped();
                }
                emitter.send(SseEmitter.event().name(name).data(data, MediaType.APPLICATION_JSON));
                if (data instanceof Delta) {
                    deltas++;
                }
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

        private void deadlineReached(int generation) {
            lock.lock();
            try {
                if (generation != deadlineGeneration || !cancel()) {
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

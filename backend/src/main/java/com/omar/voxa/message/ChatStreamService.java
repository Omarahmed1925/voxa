package com.omar.voxa.message;

import com.fasterxml.jackson.annotation.JsonInclude;
import com.omar.voxa.ai.AiMessage;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.AiProviderBusyException;
import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.ai.AiProviderException;
import com.omar.voxa.ai.GeminiPersona;
import com.omar.voxa.common.error.ApiException;
import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.common.error.ErrorCode;
import com.omar.voxa.common.error.LimitException;
import com.omar.voxa.message.dto.ChatResponse;
import com.omar.voxa.usage.InFlightLimits;
import com.omar.voxa.usage.UsageKind;
import com.omar.voxa.usage.UsageService;
import java.io.IOException;
import java.time.Duration;
import java.time.Instant;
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
 * <p>Stage 8, after step 1 (so a replay needs neither): one of the user's reply slots (429 TOO_MANY_STREAMS, shared
 * with {@code /chat} and {@code /assist}), then the {@link Preflight} (a chat unit for {@code /chat/stream}, 429
 * DAILY_LIMIT_REACHED), both before anything streams. The unit is kept when step 3 returned (written, or a duplicate
 * twin's turn), and when the <b>client</b> left after at least one {@code delta} was sent (the provider already
 * produced billable output the client received). It is given back after a provider error, our deadline, the SSE
 * timeout, a deleted conversation, or a client that left before any delta. The slot is freed and an unkept unit given
 * back when the stream thread ends, however the stream ended.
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
    private final UsageService usageService;
    private final InFlightLimits inFlightLimits;

    public ChatStreamService(ChatService chatService, AiProvider aiProvider, ChatStreamWorkers workers,
            ChatStreamProperties properties, UsageService usageService, InFlightLimits inFlightLimits) {
        this.chatService = chatService;
        this.aiProvider = aiProvider;
        this.workers = workers;
        this.properties = properties;
        this.usageService = usageService;
        this.inFlightLimits = inFlightLimits;
    }

    /** {@code delta} event data. */
    record Delta(String text) {
        @Override
        public String toString() {
            return "Delta[****]";
        }
    }

    /** {@code error} event data: the same fields as the non-streaming error body. */
    @JsonInclude(JsonInclude.Include.NON_NULL)
    record StreamError(String code, String message, Long retryAfterSeconds, Instant resetsAt, String kind) {

        static StreamError of(ApiException ex) {
            ErrorCode code = ex.errorCode();
            Long hint = ex.retryAfterBodySeconds().isPresent() ? ex.retryAfterBodySeconds().getAsLong() : null;
            return new StreamError(code.name(), code.defaultMessage(), hint, ex.resetsAt(), ex.kind());
        }
    }

    /**
     * Runs on the request thread after the stream slot is taken, before anything streams: may refuse the request
     * (429) and may return a reservation the stream then holds ({@code null} for none).
     */
    @FunctionalInterface
    interface Preflight {
        UsageService.Reservation check();
    }

    /**
     * Step 1 runs here, on the request thread; steps 2 and 3 on a stream thread.
     *
     * @param content already stripped and validated
     * @throws ConversationNotFoundException unknown or foreign conversation (before anything is streamed)
     * @throws AiProviderBusyException       every stream thread is busy (before anything is streamed)
     * @throws com.omar.voxa.common.error.TooManyStreamsException    the user's stream cap is reached
     * @throws com.omar.voxa.common.error.DailyLimitReachedException the daily chat limit is used up
     */
    public SseEmitter stream(UUID userId, UUID conversationId, String content, UUID clientMessageId) {
        return stream(userId, conversationId, content, clientMessageId,
                (history, sink) -> textReply(userId, conversationId, content, clientMessageId, history, sink),
                () -> usageService.reserve(userId, UsageKind.CHAT), properties.sseTimeout());
    }

    /**
     * The same three steps with another step 2 ({@code /assist/stream}, stage 7): {@code producer} runs on the stream
     * thread and returns the store step, which runs only if the stream is still open when it returns.
     */
    SseEmitter stream(UUID userId, UUID conversationId, String content, UUID clientMessageId, Producer producer,
            Preflight preflight) {
        return stream(userId, conversationId, content, clientMessageId, producer, preflight,
                properties.assistSseTimeout());
    }

    private SseEmitter stream(UUID userId, UUID conversationId, String content, UUID clientMessageId,
            Producer producer, Preflight preflight, Duration sseTimeout) {
        ChatService.Turn turn = chatService.prepare(userId, conversationId, content, clientMessageId);
        SseEmitter emitter = new SseEmitter(sseTimeout.toMillis());
        if (turn.replay() != null) {
            // Sent before the response starts: Spring buffers it, so there is no I/O on this thread.
            sendTerminal(emitter, "done", turn.replay());
            return emitter;
        }
        InFlightLimits.Slot slot = inFlightLimits.acquireReply(userId);
        UsageService.Reservation reservation;
        try {
            reservation = preflight.check();
        } catch (RuntimeException ex) {
            slot.release();
            throw ex;
        }
        Session session = new Session(emitter, conversationId, turn.history(), producer, slot, reservation);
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

    /** The chat unit of an {@code /assist/stream} text turn, decided on the stream thread. */
    UsageService.Reservation reserveChat(UUID userId) {
        return usageService.reserve(userId, UsageKind.CHAT);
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
         * @param notStarted runs (on this thread) exactly when {@code work} will never run, before this call throws:
         *                   the work's own clean-up runs inside {@code work} otherwise
         * @throws AiProviderBusyException every paid-work thread is busy (nothing started)
         */
        <T> T paid(Supplier<T> work, Runnable notStarted);

        /**
         * Hands a reservation taken on the stream thread to the stream: kept if the outcome writes the turn, given back
         * otherwise when the stream thread ends.
         */
        void hold(UsageService.Reservation reservation);
    }

    /** Step 3, prepared by step 2: writes the turn and returns the {@code done} data. */
    @FunctionalInterface
    interface Outcome {
        ChatService.Stored store();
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
        /** Deadline or SSE timeout: the worker writes nothing. */
        CANCELLED,
        /** The client left (disconnect, closed connection): the worker writes nothing. */
        LEFT_BY_CLIENT
    }

    /** One stream. Every send happens under {@link #lock}, so events never interleave or follow the end. */
    private final class Session {

        private final SseEmitter emitter;
        private final UUID conversationId;
        private final List<AiMessage> history;
        private final Producer producer;
        private final InFlightLimits.Slot slot;
        /** Read and written only on the stream thread once started (and in {@link #cleanUp}). */
        private UsageService.Reservation reservation;
        private final AtomicReference<State> state = new AtomicReference<>(State.STREAMING);
        private final ReentrantLock lock = new ReentrantLock();
        private final FutureTask<Void> task = new FutureTask<>(this::run, null);
        private volatile ScheduledFuture<?> heartbeat;
        private volatile ScheduledFuture<?> deadline;
        /** Bumped under the lock when the deadline moves, so a timer for the old deadline does nothing. */
        private int deadlineGeneration;
        private long startedNanos;
        private int deltas;

        Session(SseEmitter emitter, UUID conversationId, List<AiMessage> history, Producer producer,
                InFlightLimits.Slot slot, UsageService.Reservation reservation) {
            this.emitter = emitter;
            this.conversationId = conversationId;
            this.history = history;
            this.producer = producer;
            this.slot = slot;
            this.reservation = reservation;
        }

        /** The end of every stream, exactly once: gives back an unkept unit and frees the user's stream slot. */
        private void cleanUp() {
            // A cancel(true) may leave the interrupt flag set; the give-back must still reach the database.
            Thread.interrupted();
            try {
                State end = state.get();
                if ((end == State.LEFT_BY_CLIENT || end == State.CANCELLED) && deltas > 0 && reservation != null) {
                    // Part of a paid reply reached the client, which then left, or the stream hit our deadline or the
                    // SSE timeout: the unit stays used (security review 008), so a reply that outruns the deadline is
                    // never free.
                    reservation.keep();
                    log.info("Chat stream for conversation {} ended ({}) after {} deltas; the unit is kept",
                            conversationId, end == State.CANCELLED ? "deadline" : "client left", deltas);
                }
                usageService.settle(reservation);
            } finally {
                slot.release();
            }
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
                if (cancelByClient(true)) {
                    log.info("Chat stream for conversation {}: client disconnected", conversationId);
                }
            });
            emitter.onCompletion(() -> {
                if (cancelByClient(true)) {
                    log.info("Chat stream for conversation {}: closed before the end", conversationId);
                }
            });
            // Timers first: a task that ends at once still finds them to cancel.
            heartbeat = workers.every(properties.heartbeat(), this::heartbeat);
            startedNanos = System.nanoTime();
            deadline = workers.after(properties.deadline(), () -> deadlineReached(0));
            try {
                // The wrapper runs even when the task was cancelled before it started, so clean-up never leaks.
                workers.start(() -> {
                    try {
                        task.run();
                    } finally {
                        cleanUp();
                    }
                });
            } catch (RejectedExecutionException ex) {
                state.set(State.CANCELLED);
                stopTimers();
                cleanUp();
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
                    public <T> T paid(Supplier<T> work, Runnable notStarted) {
                        return awaitPaid(work, notStarted);
                    }

                    @Override
                    public void hold(UsageService.Reservation held) {
                        usageService.settle(reservation);
                        reservation = held;
                    }
                });
            } catch (StreamStopped ex) {
                return;
            } catch (AiProviderException | LimitException ex) {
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
                ChatService.Stored stored = outcome.store();
                if (reservation != null) {
                    // The reply was paid for: kept also when a duplicate twin wrote first and its turn is returned.
                    reservation.keep();
                }
                response = stored.response();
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
        private <T> T awaitPaid(Supplier<T> work, Runnable notStarted) {
            try {
                extendDeadline(properties.imageDeadline());
            } catch (RuntimeException ex) {
                notStarted.run();
                throw ex;
            }
            CompletableFuture<T> result;
            try {
                result = workers.detached(work);
            } catch (RejectedExecutionException ex) {
                notStarted.run();
                log.warn("Paid turn rejected for conversation {}: all paid-work threads busy", conversationId);
                throw new AiProviderBusyException(SATURATED_RETRY_AFTER);
            }
            result.whenComplete((value, failure) -> {
                if (failure != null && (state.get() == State.CANCELLED || state.get() == State.LEFT_BY_CLIENT)) {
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
                if (cancelByClient(false)) {
                    log.info("Chat stream for conversation {}: client disconnected after {} deltas", conversationId,
                            deltas);
                }
                throw new StreamStopped();
            } finally {
                lock.unlock();
            }
        }

        private void fail(ApiException ex) {
            lock.lock();
            try {
                if (!state.compareAndSet(State.STREAMING, State.FINISHING)) {
                    return;
                }
                stopTimers();
                if (ex instanceof AiProviderErrorException error) {
                    log.warn("AI stream error for conversation {} after {} deltas: {}", conversationId, deltas,
                            error.reason());
                } else if (ex instanceof AiProviderBusyException) {
                    log.warn("AI provider busy for conversation {} (stream)", conversationId);
                } else {
                    log.info("Stream for conversation {} refused: {}", conversationId, ex.errorCode());
                }
                sendTerminal(emitter, "error", StreamError.of(ex));
            } finally {
                lock.unlock();
            }
        }

        /** On an io thread. Skipped while an event is being written: the stream is not idle then. */
        private void heartbeat() {
            if (!lock.tryLock()) {
                return;
            }
            try {
                if (state.get() != State.STREAMING) {
                    return;
                }
                emitter.send(SseEmitter.event().comment("keepalive"));
            } catch (IOException | IllegalStateException ex) {
                if (cancelByClient(true)) {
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

        /** STREAMING -> CANCELLED from another thread (deadline, SSE timeout): interrupts the provider call. */
        private boolean cancel() {
            return cancel(true);
        }

        /** STREAMING -> LEFT_BY_CLIENT; see {@link #cleanUp} for the unit. */
        private boolean cancelByClient(boolean interrupt) {
            return cancel(interrupt, State.LEFT_BY_CLIENT);
        }

        /**
         * STREAMING -> CANCELLED. @param interrupt whether to interrupt the stream thread (not when called on it)
         *
         * @return whether this call cancelled the stream
         */
        private boolean cancel(boolean interrupt) {
            return cancel(interrupt, State.CANCELLED);
        }

        private boolean cancel(boolean interrupt, State end) {
            if (!state.compareAndSet(State.STREAMING, end)) {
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

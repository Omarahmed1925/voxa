package com.omar.voxa.message;

import jakarta.annotation.PreDestroy;
import java.time.Duration;
import java.util.concurrent.ArrayBlockingQueue;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.Delayed;
import java.util.concurrent.ExecutionException;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.ScheduledThreadPoolExecutor;
import java.util.concurrent.SynchronousQueue;
import java.util.concurrent.ThreadFactory;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.TimeoutException;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.Supplier;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.stereotype.Component;

/**
 * The threads of streamed chats (spec 006 AC9). Not exposed as {@code Executor} beans, so Boot's
 * {@code applicationTaskExecutor} and MVC async support are unchanged.
 * <ul>
 *   <li>Streams: {@code maxConcurrent} threads, no queue (a {@link SynchronousQueue}): when all are busy a new stream
 *       is rejected at once and answered 503 before anything is streamed. Idle threads time out after 60 s.</li>
 *   <li>Timers: one thread that only <em>dispatches</em> the heartbeats and deadlines of every stream to the
 *       {@code io} threads (stage 9, 006 carry-forward "shared timer-thread lock"). A heartbeat or deadline write can
 *       block on a slow client's socket or on that stream's lock; on the timer thread it would delay every other
 *       stream's timers. Each periodic task has at most one run pending, so the bounded {@code io} queue cannot fill
 *       with beats of one stuck stream; a deadline that finds the queue full is retried shortly.</li>
 *   <li>Paid work (spec 007 AC28): {@code maxConcurrent} more threads, no queue, for the generate-and-store step of
 *       an image turn. A stream only waits for it, so a client disconnect or the deadline interrupts the wait and never
 *       the work: the paid image is stored and a retry with the same clientMessageId replays it. Shutdown waits up
 *       to {@link #PAID_SHUTDOWN_WAIT} for running paid work, so a billed image is stored before the pool goes.</li>
 * </ul>
 */
@Component
@EnableConfigurationProperties(ChatStreamProperties.class)
public class ChatStreamWorkers {

    /** How long shutdown waits for running paid work (an image call plus its store). */
    static final Duration PAID_SHUTDOWN_WAIT = Duration.ofSeconds(30);
    /** The delay before a deadline that found every {@code io} thread busy is dispatched again. */
    static final Duration REDISPATCH_DELAY = Duration.ofMillis(50);

    private static final Logger log = LoggerFactory.getLogger(ChatStreamWorkers.class);

    private final ThreadPoolExecutor streams;
    private final ScheduledThreadPoolExecutor timers;
    private final ThreadPoolExecutor io;
    private final ThreadPoolExecutor paid;

    public ChatStreamWorkers(ChatStreamProperties properties) {
        streams = new ThreadPoolExecutor(properties.maxConcurrent(), properties.maxConcurrent(), 60, TimeUnit.SECONDS,
                new SynchronousQueue<>(), named("chat-stream-"), new ThreadPoolExecutor.AbortPolicy());
        streams.allowCoreThreadTimeOut(true);
        timers = new ScheduledThreadPoolExecutor(1, named("chat-stream-timer-"));
        timers.setRemoveOnCancelPolicy(true);
        // At most one heartbeat and one deadline pending per stream: the queue holds them all.
        io = new ThreadPoolExecutor(properties.maxConcurrent(), properties.maxConcurrent(), 60, TimeUnit.SECONDS,
                new ArrayBlockingQueue<>(2 * properties.maxConcurrent()), named("chat-stream-io-"),
                new ThreadPoolExecutor.AbortPolicy());
        io.allowCoreThreadTimeOut(true);
        paid = new ThreadPoolExecutor(properties.maxConcurrent(), properties.maxConcurrent(), 60, TimeUnit.SECONDS,
                new SynchronousQueue<>(), named("paid-turn-"), new ThreadPoolExecutor.AbortPolicy());
        paid.allowCoreThreadTimeOut(true);
    }

    /** @throws RejectedExecutionException every stream thread is busy */
    void start(Runnable task) {
        streams.execute(task);
    }

    /**
     * Runs {@code work} on a paid-work thread that nothing interrupts.
     *
     * @throws RejectedExecutionException every paid-work thread is busy
     */
    <T> CompletableFuture<T> detached(Supplier<T> work) {
        return CompletableFuture.supplyAsync(work, paid);
    }

    /**
     * Runs {@code task} every {@code period} on an {@code io} thread. A run is skipped while the previous one is still
     * pending or running (a stuck write), or when every {@code io} thread is busy.
     */
    ScheduledFuture<?> every(Duration period, Runnable task) {
        long millis = period.toMillis();
        AtomicBoolean pending = new AtomicBoolean();
        Runnable once = () -> {
            try {
                task.run();
            } finally {
                pending.set(false);
            }
        };
        return timers.scheduleAtFixedRate(() -> {
            if (!pending.compareAndSet(false, true)) {
                return;
            }
            try {
                io.execute(once);
            } catch (RejectedExecutionException ex) {
                pending.set(false);
            }
        }, millis, millis, TimeUnit.MILLISECONDS);
    }

    /**
     * Runs {@code task} once after {@code delay} on an {@code io} thread (retried shortly while all are busy). Cancelling
     * the returned future also stops a retry that is already scheduled and a dispatched run that has not started (009
     * carry-forward: the stream is done, so its deadline must not fire late).
     */
    ScheduledFuture<?> after(Duration delay, Runnable task) {
        AtomicBoolean cancelled = new AtomicBoolean();
        Runnable unlessCancelled = () -> {
            if (!cancelled.get()) {
                task.run();
            }
        };
        ScheduledFuture<?> first = timers.schedule(() -> dispatch(unlessCancelled, cancelled), delay.toMillis(),
                TimeUnit.MILLISECONDS);
        return new CancelAllFuture(first, cancelled);
    }

    private void dispatch(Runnable task, AtomicBoolean cancelled) {
        if (cancelled.get()) {
            return;
        }
        try {
            io.execute(task);
        } catch (RejectedExecutionException ex) {
            if (!timers.isShutdown()) {
                timers.schedule(() -> dispatch(task, cancelled), REDISPATCH_DELAY.toMillis(), TimeUnit.MILLISECONDS);
            }
        }
    }

    /** The first scheduled dispatch; {@link #cancel} also marks every later retry of it as cancelled. */
    private static final class CancelAllFuture implements ScheduledFuture<Object> {
        private final ScheduledFuture<?> first;
        private final AtomicBoolean cancelled;

        CancelAllFuture(ScheduledFuture<?> first, AtomicBoolean cancelled) {
            this.first = first;
            this.cancelled = cancelled;
        }

        @Override
        public boolean cancel(boolean mayInterruptIfRunning) {
            cancelled.set(true);
            return first.cancel(mayInterruptIfRunning);
        }

        @Override
        public boolean isCancelled() {
            return cancelled.get();
        }

        @Override
        public boolean isDone() {
            return cancelled.get() || first.isDone();
        }

        @Override
        public Object get() throws InterruptedException, ExecutionException {
            return first.get();
        }

        @Override
        public Object get(long timeout, TimeUnit unit) throws InterruptedException, ExecutionException,
                TimeoutException {
            return first.get(timeout, unit);
        }

        @Override
        public long getDelay(TimeUnit unit) {
            return first.getDelay(unit);
        }

        @Override
        public int compareTo(Delayed other) {
            return first.compareTo(other);
        }
    }

    /** Streams running now (tests). */
    int active() {
        return streams.getActiveCount();
    }

    /** Paid turns running now (tests). */
    int activePaid() {
        return paid.getActiveCount();
    }

    /** Interrupts running streams: their provider calls are cancelled and nothing is written. */
    @PreDestroy
    void shutdown() {
        streams.shutdownNow();
        timers.shutdownNow();
        io.shutdownNow();
        // Not interrupted: a running image call may already be billed. Waited for (007 carry-forward), bounded.
        paid.shutdown();
        try {
            if (!paid.awaitTermination(PAID_SHUTDOWN_WAIT.toMillis(), TimeUnit.MILLISECONDS)) {
                log.warn("Shutdown: {} paid turns still running after {} s", paid.getActiveCount(),
                        PAID_SHUTDOWN_WAIT.toSeconds());
            }
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
        }
    }

    /** Whether the paid pool has finished (tests). */
    boolean paidTerminated() {
        return paid.isTerminated();
    }

    private static ThreadFactory named(String prefix) {
        AtomicInteger count = new AtomicInteger();
        return runnable -> {
            Thread thread = new Thread(runnable, prefix + count.incrementAndGet());
            thread.setDaemon(true);
            return thread;
        };
    }
}

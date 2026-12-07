package com.omar.voxa.message;

import jakarta.annotation.PreDestroy;
import java.util.concurrent.RejectedExecutionException;
import java.util.concurrent.ScheduledFuture;
import java.util.concurrent.ScheduledThreadPoolExecutor;
import java.util.concurrent.SynchronousQueue;
import java.util.concurrent.ThreadFactory;
import java.util.concurrent.ThreadPoolExecutor;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.stereotype.Component;

/**
 * The threads of streamed chats (spec 006 AC9). Not exposed as {@code Executor} beans, so Boot's
 * {@code applicationTaskExecutor} and MVC async support are unchanged.
 * <ul>
 *   <li>Streams: {@code maxConcurrent} threads, no queue (a {@link SynchronousQueue}): when all are busy a new stream
 *       is rejected at once and answered 503 before anything is streamed. Idle threads time out after 60 s.</li>
 *   <li>Timers: one thread for the heartbeats and deadlines of every stream; it only writes small frames.</li>
 * </ul>
 */
@Component
@EnableConfigurationProperties(ChatStreamProperties.class)
public class ChatStreamWorkers {

    private final ThreadPoolExecutor streams;
    private final ScheduledThreadPoolExecutor timers;

    public ChatStreamWorkers(ChatStreamProperties properties) {
        streams = new ThreadPoolExecutor(properties.maxConcurrent(), properties.maxConcurrent(), 60, TimeUnit.SECONDS,
                new SynchronousQueue<>(), named("chat-stream-"), new ThreadPoolExecutor.AbortPolicy());
        streams.allowCoreThreadTimeOut(true);
        timers = new ScheduledThreadPoolExecutor(1, named("chat-stream-timer-"));
        timers.setRemoveOnCancelPolicy(true);
    }

    /** @throws RejectedExecutionException every stream thread is busy */
    void start(Runnable task) {
        streams.execute(task);
    }

    ScheduledFuture<?> every(java.time.Duration period, Runnable task) {
        long millis = period.toMillis();
        return timers.scheduleAtFixedRate(task, millis, millis, TimeUnit.MILLISECONDS);
    }

    ScheduledFuture<?> after(java.time.Duration delay, Runnable task) {
        return timers.schedule(task, delay.toMillis(), TimeUnit.MILLISECONDS);
    }

    /** Streams running now (tests). */
    int active() {
        return streams.getActiveCount();
    }

    /** Interrupts running streams: their provider calls are cancelled and nothing is written. */
    @PreDestroy
    void shutdown() {
        streams.shutdownNow();
        timers.shutdownNow();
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

package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.Duration;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;

/**
 * Stage 9 (006 carry-forward "shared timer-thread lock", 007 "pool not awaited on shutdown"): one stuck heartbeat or
 * deadline write never delays the timers of other streams, a stuck periodic task never piles up runs, and shutdown
 * waits for running paid work.
 */
class ChatStreamWorkersTest {

    private final ChatStreamWorkers workers = new ChatStreamWorkers(new ChatStreamProperties(Duration.ofSeconds(120),
            Duration.ofSeconds(15), 4, Duration.ofSeconds(180)));
    private final CountDownLatch unblock = new CountDownLatch(1);

    @AfterEach
    void tearDown() {
        unblock.countDown();
        workers.shutdown();
    }

    @Test
    void aBlockedTimerTaskDoesNotDelayAnotherStreamsDeadline() throws Exception {
        CountDownLatch stuck = new CountDownLatch(1);
        // Stream A's heartbeat blocks, like a write to a client that stopped reading.
        workers.every(Duration.ofMillis(20), () -> {
            stuck.countDown();
            await(unblock);
        });
        assertThat(stuck.await(2, TimeUnit.SECONDS)).isTrue();

        // Stream B's deadline still fires on time, on an io thread, never on the timer thread.
        AtomicReference<String> thread = new AtomicReference<>();
        CountDownLatch fired = new CountDownLatch(1);
        long start = System.nanoTime();
        workers.after(Duration.ofMillis(50), () -> {
            thread.set(Thread.currentThread().getName());
            fired.countDown();
        });
        assertThat(fired.await(2, TimeUnit.SECONDS)).isTrue();
        assertThat(Duration.ofNanos(System.nanoTime() - start)).isLessThan(Duration.ofSeconds(1));
        assertThat(thread.get()).startsWith("chat-stream-io-");
    }

    @Test
    void aCancelledDeadlineNeverRunsEvenWhenItWasWaitingForAFreeThread() throws Exception {
        // 4 io threads busy and the 8 queue slots full: the next deadline is re-dispatched every 50 ms.
        CountDownLatch busy = new CountDownLatch(12);
        for (int i = 0; i < 12; i++) {
            workers.after(Duration.ZERO, () -> {
                busy.countDown();
                await(unblock);
            });
        }
        Thread.sleep(150);
        AtomicInteger fired = new AtomicInteger();
        var deadline = workers.after(Duration.ZERO, fired::incrementAndGet);
        Thread.sleep(150); // its first dispatch was rejected; a retry is scheduled
        deadline.cancel(false); // the stream finished

        unblock.countDown();
        assertThat(busy.await(2, TimeUnit.SECONDS)).isTrue();
        Thread.sleep(300); // several retry periods
        assertThat(fired.get()).isZero();
        assertThat(deadline.isCancelled()).isTrue();

        // Control: an uncancelled deadline does run.
        AtomicInteger control = new AtomicInteger();
        workers.after(Duration.ZERO, control::incrementAndGet);
        Thread.sleep(200);
        assertThat(control.get()).isEqualTo(1);
    }

    @Test
    void aStuckPeriodicTaskHasAtMostOneRunPending() throws Exception {
        AtomicInteger runs = new AtomicInteger();
        workers.every(Duration.ofMillis(10), () -> {
            runs.incrementAndGet();
            await(unblock);
        });
        Thread.sleep(300); // about 30 periods while the first run is stuck
        assertThat(runs.get()).isEqualTo(1);
        unblock.countDown();
        // The pending run starts once the stuck one returns: poll with a deadline, not a fixed sleep.
        long deadline = System.nanoTime() + TimeUnit.SECONDS.toNanos(5);
        while (runs.get() < 2 && System.nanoTime() < deadline) {
            Thread.onSpinWait();
            Thread.sleep(5);
        }
        assertThat(runs.get()).isGreaterThan(1);
    }

    @Test
    void shutdownWaitsForRunningPaidWork() throws Exception {
        CountDownLatch started = new CountDownLatch(1);
        AtomicInteger stored = new AtomicInteger();
        workers.detached(() -> {
            started.countDown();
            sleep(300);
            stored.incrementAndGet();
            return null;
        });
        assertThat(started.await(2, TimeUnit.SECONDS)).isTrue();
        workers.shutdown();
        assertThat(stored.get()).isEqualTo(1);
        assertThat(workers.paidTerminated()).isTrue();
    }

    private static void await(CountDownLatch latch) {
        try {
            latch.await(5, TimeUnit.SECONDS);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }

    private static void sleep(long millis) {
        try {
            Thread.sleep(millis);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
        }
    }
}

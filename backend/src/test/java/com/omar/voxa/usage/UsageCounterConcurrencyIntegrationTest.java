package com.omar.voxa.usage;

import static org.assertj.core.api.Assertions.assertThat;

import com.omar.voxa.PostgresIntegrationTestBase;
import java.time.Instant;
import java.time.LocalDate;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.Callable;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * Spec 008 AC2-AC3 on a real Postgres: the conditional upsert never overshoots under concurrency, gives back without
 * going negative or losing updates, and counts per user, per day and per kind.
 */
class UsageCounterConcurrencyIntegrationTest extends PostgresIntegrationTestBase {

    private static final LocalDate DAY = LocalDate.parse("2026-12-05");

    @Autowired
    private UsageCounterRepository repository;

    @Autowired
    private JdbcTemplate jdbc;

    private final ExecutorService pool = Executors.newFixedThreadPool(32);

    @AfterEach
    void stop() {
        pool.shutdownNow();
    }

    private UUID user() {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO users (id, email, password_hash, display_name, created_at) VALUES (?, ?, ?, ?, ?)",
                id, "usage-" + id + "@example.com", "x".repeat(60), "Usage", java.sql.Timestamp.from(Instant.now()));
        return id;
    }

    private int chatCount(UUID user, LocalDate day) {
        return repository.find(user, day).chat();
    }

    private <T> List<T> all(List<Callable<T>> tasks) throws Exception {
        CountDownLatch start = new CountDownLatch(1);
        List<Future<T>> futures = new ArrayList<>();
        for (Callable<T> task : tasks) {
            futures.add(pool.submit(() -> {
                start.await();
                return task.call();
            }));
        }
        start.countDown();
        List<T> results = new ArrayList<>();
        for (Future<T> future : futures) {
            results.add(future.get());
        }
        return results;
    }

    @Test
    void sixtyParallelReservesAtLimitThirtyTakeExactlyThirty() throws Exception {
        UUID user = user();
        List<Callable<Boolean>> tasks = new ArrayList<>();
        for (int i = 0; i < 60; i++) {
            tasks.add(() -> repository.reserve(user, DAY, UsageKind.CHAT, 30));
        }

        List<Boolean> results = all(tasks);

        assertThat(results.stream().filter(Boolean::booleanValue).count()).isEqualTo(30);
        assertThat(results.stream().filter(taken -> !taken).count()).isEqualTo(30);
        assertThat(chatCount(user, DAY)).isEqualTo(30);
        assertThat(repository.find(user, DAY).image()).isZero();
    }

    @Test
    void concurrentReservesAndGiveBacksLoseNothingAndNeverGoNegative() throws Exception {
        UUID user = user();
        for (int i = 0; i < 20; i++) {
            assertThat(repository.reserve(user, DAY, UsageKind.IMAGE, 1000)).isTrue();
        }
        // 40 reserves and 20 give-backs at once (plus 10 give-backs on an empty counter of another kind).
        List<Callable<Boolean>> tasks = new ArrayList<>();
        for (int i = 0; i < 40; i++) {
            tasks.add(() -> repository.reserve(user, DAY, UsageKind.IMAGE, 1000));
        }
        for (int i = 0; i < 20; i++) {
            tasks.add(() -> {
                repository.release(user, DAY, UsageKind.IMAGE);
                return true;
            });
        }
        for (int i = 0; i < 10; i++) {
            tasks.add(() -> {
                repository.release(user, DAY, UsageKind.CHAT);
                return true;
            });
        }

        all(tasks);

        assertThat(repository.find(user, DAY).image()).isEqualTo(40);
        assertThat(chatCount(user, DAY)).isZero();
        // A give-back for a missing row (no use that day) creates nothing.
        repository.release(user, DAY.plusDays(1), UsageKind.CHAT);
        assertThat(jdbc.queryForObject("select count(*) from usage_counters where user_id = ?", Integer.class, user))
                .isEqualTo(1);
    }

    @Test
    void countsArePerUserPerDayAndPerKind() {
        UUID ann = user();
        UUID bob = user();
        for (int i = 0; i < 3; i++) {
            assertThat(repository.reserve(ann, DAY, UsageKind.CHAT, 3)).isTrue();
        }
        assertThat(repository.reserve(ann, DAY, UsageKind.CHAT, 3)).isFalse();

        assertThat(repository.reserve(ann, DAY, UsageKind.IMAGE, 3)).isTrue();
        assertThat(repository.reserve(bob, DAY, UsageKind.CHAT, 3)).isTrue();
        assertThat(repository.reserve(ann, DAY.plusDays(1), UsageKind.CHAT, 3)).isTrue();

        assertThat(repository.find(ann, DAY)).isEqualTo(new UsageCounterRepository.Counts(3, 1));
        assertThat(repository.find(bob, DAY)).isEqualTo(new UsageCounterRepository.Counts(1, 0));
        assertThat(repository.find(ann, DAY.plusDays(1))).isEqualTo(new UsageCounterRepository.Counts(1, 0));
        assertThat(repository.find(bob, DAY.plusDays(2))).isEqualTo(new UsageCounterRepository.Counts(0, 0));
    }
}

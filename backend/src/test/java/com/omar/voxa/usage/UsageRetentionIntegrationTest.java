package com.omar.voxa.usage;

import static org.assertj.core.api.Assertions.assertThat;

import com.omar.voxa.PostgresIntegrationTestBase;
import java.sql.Date;
import java.time.Clock;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * Stage 9 (008 database LOW "usage_counters retention"): the daily job deletes counter rows older than
 * {@code voxa.limits.retention-days} (30) on real Postgres, keeps the recent ones and today's, and touches no other
 * user's recent rows.
 */
class UsageRetentionIntegrationTest extends PostgresIntegrationTestBase {

    @Autowired
    private UsageService usageService;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private Clock clock;

    private UUID user(String name) {
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO users (id, email, password_hash, display_name) VALUES (?, ?, 'x', ?)", id,
                name + "-" + id + "@example.com", name);
        return id;
    }

    private void counter(UUID user, LocalDate day) {
        jdbc.update("INSERT INTO usage_counters (user_id, day, chat_count) VALUES (?, ?, 1)", user, Date.valueOf(day));
    }

    private int rows(UUID user) {
        return jdbc.queryForObject("SELECT count(*) FROM usage_counters WHERE user_id = ?", Integer.class, user);
    }

    @Test
    void rowsOlderThanTheRetentionAreDeletedAndRecentOnesKept() {
        LocalDate today = LocalDate.ofInstant(clock.instant(), ZoneOffset.UTC);
        UUID ann = user("ann");
        UUID bob = user("bob");
        counter(ann, today.minusDays(400));
        counter(ann, today.minusDays(31));
        counter(ann, today.minusDays(30));
        counter(ann, today);
        counter(bob, today.minusDays(1));

        int deleted = usageService.deleteOldCounters();

        assertThat(deleted).isGreaterThanOrEqualTo(2);
        assertThat(jdbc.queryForList("SELECT day FROM usage_counters WHERE user_id = ? ORDER BY day", LocalDate.class,
                ann)).containsExactly(today.minusDays(30), today);
        assertThat(rows(bob)).isEqualTo(1);
        // Idempotent: a second run (another instance) finds nothing of these users to delete.
        usageService.deleteOldCounters();
        assertThat(rows(ann)).isEqualTo(2);
    }

    @Test
    void largeBacklogsAreDeletedInBatches() {
        LocalDate old = LocalDate.ofInstant(clock.instant(), ZoneOffset.UTC).minusDays(100);
        UUID cara = user("cara");
        for (int i = 0; i < 12; i++) {
            counter(cara, old.minusDays(i));
        }
        UsageCounterRepository repository = new UsageCounterRepository(jdbc);
        assertThat(repository.deleteBefore(old.plusDays(1), 5)).isGreaterThanOrEqualTo(12);
        assertThat(rows(cara)).isZero();
    }
}

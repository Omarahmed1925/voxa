package com.omar.voxa.usage;

import java.time.LocalDate;
import java.util.UUID;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * {@code usage_counters} in plain SQL. Each statement runs on its own (auto-commit) and is never part of a longer
 * transaction, so no row lock is held across an AI call. Column names come from {@link UsageKind}, never from input.
 */
@Repository
public class UsageCounterRepository {

    /** Today's counts of one user; zeros when there is no row. */
    public record Counts(int chat, int image) {
        static final Counts ZERO = new Counts(0, 0);

        public int of(UsageKind kind) {
            return kind == UsageKind.CHAT ? chat : image;
        }
    }

    private final JdbcTemplate jdbc;

    public UsageCounterRepository(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * Takes one unit if the count is below {@code limit}, in one atomic statement: the first call of the day inserts
     * the row with 1, later calls increment only while below the limit (the row lock of ON CONFLICT serialises
     * concurrent calls, so the limit is never overshot).
     *
     * @param limit at least 1 (a limit of 0 is refused by the caller without a statement)
     * @return whether a unit was taken
     */
    public boolean reserve(UUID userId, LocalDate day, UsageKind kind, int limit) {
        String column = kind.column();
        String sql = "INSERT INTO usage_counters (user_id, day, chat_count, image_count) VALUES (?, ?, ?, ?) "
                + "ON CONFLICT (user_id, day) DO UPDATE SET " + column + " = usage_counters." + column + " + 1 "
                + "WHERE usage_counters." + column + " < ? RETURNING " + column;
        Integer taken = jdbc.query(sql, rs -> rs.next() ? rs.getInt(1) : null, userId, day,
                kind == UsageKind.CHAT ? 1 : 0, kind == UsageKind.IMAGE ? 1 : 0, limit);
        return taken != null;
    }

    /** Gives one unit back; never below zero, and a missing row (account deleted meanwhile) is a no-op. */
    public void release(UUID userId, LocalDate day, UsageKind kind) {
        String column = kind.column();
        jdbc.update("UPDATE usage_counters SET " + column + " = GREATEST(" + column + " - 1, 0) "
                + "WHERE user_id = ? AND day = ?", userId, day);
    }

    /**
     * Deletes the rows of days before {@code day}, in batches so no single statement locks many rows.
     *
     * @return how many rows were deleted
     */
    public int deleteBefore(LocalDate day, int batch) {
        int total = 0;
        int deleted;
        do {
            deleted = jdbc.update("""
                    DELETE FROM usage_counters WHERE ctid IN (
                        SELECT ctid FROM usage_counters WHERE day < ? LIMIT ?)
                    """, day, batch);
            total += deleted;
        } while (deleted == batch);
        return total;
    }

    /** Read-only: never creates a row. */
    public Counts find(UUID userId, LocalDate day) {
        Counts counts = jdbc.query("SELECT chat_count, image_count FROM usage_counters WHERE user_id = ? AND day = ?",
                rs -> rs.next() ? new Counts(rs.getInt(1), rs.getInt(2)) : null, userId, day);
        return counts != null ? counts : Counts.ZERO;
    }
}

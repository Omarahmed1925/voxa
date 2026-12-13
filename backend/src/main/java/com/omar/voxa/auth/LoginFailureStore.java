package com.omar.voxa.auth;

import java.sql.Timestamp;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Repository;

/**
 * {@code login_failures} and {@code login_known_sources} (V8, V9): lockout state in Postgres, rows per (email, client
 * source), per (email, client network) and per email (the empty {@link #EMAIL_WIDE} source hash, the ceiling), so it
 * survives restarts, is exact under concurrency (row lock of the upsert) and has no in-memory capacity an attacker
 * could exhaust. Each method is one auto-committed statement (two for {@link #rememberSuccess}); callers never hold a
 * transaction around the password check.
 */
@Repository
public class LoginFailureStore {

    /** The source hash of the per-email row (all sources together). */
    static final byte[] EMAIL_WIDE = new byte[0];

    private final JdbcTemplate jdbc;

    public LoginFailureStore(JdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /**
     * Atomically counts one attempt as a failure in advance, unless the email is locked or its window already holds
     * {@code maxFailures} attempts. An expired window (or an ended lock) starts over at 1.
     *
     * @return the row's count including this attempt (1: the first in its window), or {@code null} when refused
     */
    public Integer reserve(byte[] emailHash, byte[] sourceHash, Instant now, Duration window, int maxFailures) {
        Timestamp at = Timestamp.from(now);
        Timestamp cutoff = Timestamp.from(now.minus(window));
        List<Integer> reserved = jdbc.queryForList("""
                INSERT INTO login_failures AS f (email_hash, source_hash, failures, window_start, locked_until)
                VALUES (?, ?, 1, ?, NULL)
                ON CONFLICT (email_hash, source_hash) DO UPDATE SET
                    failures     = CASE WHEN f.window_start <= ? OR f.locked_until IS NOT NULL
                                        THEN 1 ELSE f.failures + 1 END,
                    window_start = CASE WHEN f.window_start <= ? OR f.locked_until IS NOT NULL
                                        THEN EXCLUDED.window_start ELSE f.window_start END,
                    locked_until = NULL
                WHERE (f.locked_until IS NULL OR f.locked_until <= ?)
                  AND (f.window_start <= ? OR f.locked_until IS NOT NULL OR f.failures < ?)
                RETURNING f.failures
                """, Integer.class, emailHash, sourceHash, at, cutoff, cutoff, at, cutoff, maxFailures);
        return reserved.isEmpty() ? null : reserved.get(0);
    }

    /** When the lock of {@code emailHash} ends, or {@code null} when it is not locked at {@code now}. */
    public Instant lockedUntil(byte[] emailHash, byte[] sourceHash, Instant now) {
        List<Timestamp> until = jdbc.queryForList("""
                SELECT locked_until FROM login_failures
                WHERE email_hash = ? AND source_hash = ? AND locked_until > ?
                """, Timestamp.class, emailHash, sourceHash, Timestamp.from(now));
        return until.isEmpty() ? null : until.get(0).toInstant();
    }

    /**
     * A reserved attempt failed: the count stays; at {@code maxFailures} the email locks until {@code lockedUntil}.
     *
     * @return {@code true} when this failure locked the email
     */
    public boolean lockIfReached(byte[] emailHash, byte[] sourceHash, int maxFailures, Instant lockedUntil) {
        return jdbc.update("""
                UPDATE login_failures SET locked_until = ?
                WHERE email_hash = ? AND source_hash = ? AND failures >= ? AND locked_until IS NULL
                """, Timestamp.from(lockedUntil), emailHash, sourceHash, maxFailures) == 1;
    }

    /** The right password: the failures of that (email, source) row are forgotten. */
    public void clear(byte[] emailHash, byte[] sourceHash) {
        jdbc.update("DELETE FROM login_failures WHERE email_hash = ? AND source_hash = ?", emailHash, sourceHash);
    }

    /**
     * A reserved attempt ended without an outcome (an unexpected error), or (per-email row) succeeded: it is not
     * counted.
     */
    public void release(byte[] emailHash, byte[] sourceHash) {
        jdbc.update("""
                UPDATE login_failures SET failures = GREATEST(failures - 1, 0)
                WHERE email_hash = ? AND source_hash = ? AND locked_until IS NULL
                """, emailHash, sourceHash);
    }

    /** Remembers a successful login of {@code emailHash} from {@code sourceHash}; keeps the newest {@code keep}. */
    public void rememberSuccess(byte[] emailHash, byte[] sourceHash, Instant at, int keep) {
        jdbc.update("""
                INSERT INTO login_known_sources (email_hash, source_hash, last_success_at) VALUES (?, ?, ?)
                ON CONFLICT (email_hash, source_hash) DO UPDATE SET last_success_at = EXCLUDED.last_success_at
                """, emailHash, sourceHash, Timestamp.from(at));
        jdbc.update("""
                DELETE FROM login_known_sources
                WHERE email_hash = ? AND source_hash NOT IN (
                    SELECT source_hash FROM login_known_sources WHERE email_hash = ?
                    ORDER BY last_success_at DESC, source_hash LIMIT ?)
                """, emailHash, emailHash, keep);
    }

    /** Whether {@code sourceHash} logged in to {@code emailHash} successfully after {@code since}. */
    public boolean knownSource(byte[] emailHash, byte[] sourceHash, Instant since) {
        return !jdbc.queryForList("""
                SELECT 1 FROM login_known_sources
                WHERE email_hash = ? AND source_hash = ? AND last_success_at > ?
                """, Integer.class, emailHash, sourceHash, Timestamp.from(since)).isEmpty();
    }

    /** Forgets every known source of {@code emailHash} (account deletion). */
    public void forgetSources(byte[] emailHash) {
        jdbc.update("DELETE FROM login_known_sources WHERE email_hash = ?", (Object) emailHash);
    }

    /** Deletes known sources whose last success is at or before {@code before}. @return how many */
    public int deleteExpiredSources(Instant before) {
        return jdbc.update("DELETE FROM login_known_sources WHERE last_success_at <= ?", Timestamp.from(before));
    }

    /** Deletes rows whose window and lock have both ended. @return how many */
    public int deleteExpired(Instant now, Duration window) {
        return jdbc.update("""
                DELETE FROM login_failures
                WHERE window_start <= ? AND (locked_until IS NULL OR locked_until <= ?)
                """, Timestamp.from(now.minus(window)), Timestamp.from(now));
    }

    /** Rows (tests). */
    int count() {
        Integer rows = jdbc.queryForObject("SELECT count(*) FROM login_failures", Integer.class);
        return rows == null ? 0 : rows;
    }
}

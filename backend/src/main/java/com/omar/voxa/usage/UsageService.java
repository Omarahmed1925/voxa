package com.omar.voxa.usage;

import com.omar.voxa.common.error.DailyLimitReachedException;
import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.common.error.TokenKind;
import java.time.Clock;
import java.time.Instant;
import java.time.LocalDate;
import java.time.ZoneOffset;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicBoolean;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Service;

/**
 * Daily limits (spec 008): <b>reserve, then refund</b>. A counted call takes one unit before the AI call
 * ({@link #reserve}) and gives it back unless the call was paid for ({@link #settle} after {@link Reservation#keep}).
 * The day is the UTC date of the injectable {@link Clock}; the reservation remembers its day, so a call that crosses
 * midnight gives back the unit of the day it took it from.
 *
 * <p>The rule (round 2, orchestrator decision after the security review; replaces AC5's "disconnect counts 0"): a unit
 * is kept when the provider's answer was obtained and stored, including a duplicate send whose twin wrote first (its
 * answer was paid for), and when the <b>client</b> left a stream after at least one {@code delta} reached it. Given
 * back: provider errors, busy, blocked or empty answers, our deadline and SSE timeout, a deleted conversation, a client
 * that left before any delta, and every 4xx/5xx before the AI call. Logs carry the user id and fixed labels only.
 */
@Service
@EnableConfigurationProperties(UsageLimitsProperties.class)
public class UsageService {

    private static final Logger log = LoggerFactory.getLogger(UsageService.class);

    /** Rows per retention delete statement. */
    static final int RETENTION_BATCH = 5_000;

    /** The default retention schedule (00:17 UTC), overridable as {@code voxa.limits.retention-cron}. */
    static final String RETENTION_CRON = "0 17 0 * * *";

    private final UsageCounterRepository repository;
    private final UsageLimitsProperties limits;
    private final Clock clock;

    public UsageService(UsageCounterRepository repository, UsageLimitsProperties limits, Clock clock) {
        this.repository = repository;
        this.limits = limits;
        this.clock = clock;
    }

    /** One taken unit. {@link #keep} once the turn is written; {@link UsageService#settle} always, at the end. */
    public static final class Reservation {
        private final UUID userId;
        private final LocalDate day;
        private final UsageKind kind;
        private final AtomicBoolean kept = new AtomicBoolean();
        private final AtomicBoolean settled = new AtomicBoolean();

        Reservation(UUID userId, LocalDate day, UsageKind kind) {
            this.userId = userId;
            this.day = day;
            this.kind = kind;
        }

        /** The turn was written by this request: the unit stays used. */
        public void keep() {
            kept.set(true);
        }

        public UsageKind kind() {
            return kind;
        }

        public boolean kept() {
            return kept.get();
        }

        @Override
        public String toString() {
            return "Reservation[" + kind + "]";
        }
    }

    /** Today's counts and limits (read-only, never creates a row). */
    public record Today(LocalDate date, Instant resetsAt, int chatUsed, int chatLimit, int imageUsed, int imageLimit) {
    }

    /**
     * Takes one unit of {@code kind} for today.
     *
     * @throws DailyLimitReachedException the limit is used up (nothing taken)
     * @throws TokenInvalidException      the user no longer exists (deleted with a still-valid access token)
     */
    public Reservation reserve(UUID userId, UsageKind kind) {
        Instant now = clock.instant();
        LocalDate day = day(now);
        int limit = limits.limit(kind);
        boolean taken;
        try {
            taken = limit > 0 && repository.reserve(userId, day, kind, limit);
        } catch (DataIntegrityViolationException ex) {
            // fk_usage_counters_user_id: the account was deleted after the token was checked.
            throw new TokenInvalidException(TokenKind.ACCESS);
        }
        if (!taken) {
            log.info("Daily {} limit reached for user {}", kind, userId);
            throw new DailyLimitReachedException(kind.name(), now, resetsAt(day));
        }
        return new Reservation(userId, day, kind);
    }

    /**
     * Ends a reservation: gives the unit back unless it was kept. Idempotent (a second call does nothing) and
     * {@code null}-safe. Never throws: a failed give-back is logged with a fixed label and the request keeps its own
     * result (spec 008 AC6); the unit then stays used, never more than the limit.
     */
    public void settle(Reservation reservation) {
        if (reservation == null || !reservation.settled.compareAndSet(false, true) || reservation.kept()) {
            return;
        }
        try {
            repository.release(reservation.userId, reservation.day, reservation.kind);
        } catch (RuntimeException ex) {
            log.warn("Usage give-back failed for user {} ({}): {}", reservation.userId, reservation.kind,
                    ex.getClass().getSimpleName());
        }
    }

    /**
     * The pre-check of {@code /assist} and {@code /assist/stream}: refuses (as CHAT) a request whose chat and image
     * limits are both used up today, before the paid classification call. One read; the reserve still decides for a
     * request that passes.
     *
     * @throws DailyLimitReachedException both kinds are used up (kind CHAT)
     */
    public void requireAnyLeft(UUID userId) {
        Instant now = clock.instant();
        LocalDate day = day(now);
        UsageCounterRepository.Counts counts = repository.find(userId, day);
        if (left(counts, UsageKind.CHAT) || left(counts, UsageKind.IMAGE)) {
            return;
        }
        log.info("Daily limits both reached for user {}", userId);
        throw new DailyLimitReachedException(UsageKind.CHAT.name(), now, resetsAt(day));
    }

    private boolean left(UsageCounterRepository.Counts counts, UsageKind kind) {
        int limit = limits.limit(kind);
        return limit > 0 && counts.of(kind) < limit;
    }

    /**
     * Retention (stage 9): deletes counter rows older than {@code retentionDays}. Daily at 00:17 UTC, after the reset;
     * any instance may run it (the delete is idempotent).
     */
    @Scheduled(cron = "${voxa.limits.retention-cron:" + RETENTION_CRON + "}", zone = "UTC")
    public int deleteOldCounters() {
        LocalDate cutoff = day(clock.instant()).minusDays(limits.retentionDays());
        int deleted = repository.deleteBefore(cutoff, RETENTION_BATCH);
        if (deleted > 0) {
            log.info("Usage retention removed {} counter rows", deleted);
        }
        return deleted;
    }

    public Today today(UUID userId) {
        LocalDate day = day(clock.instant());
        UsageCounterRepository.Counts counts = repository.find(userId, day);
        return new Today(day, resetsAt(day), counts.chat(), limits.chatPerDay(), counts.image(), limits.imagePerDay());
    }

    static LocalDate day(Instant now) {
        return LocalDate.ofInstant(now, ZoneOffset.UTC);
    }

    static Instant resetsAt(LocalDate day) {
        return day.plusDays(1).atStartOfDay(ZoneOffset.UTC).toInstant();
    }
}

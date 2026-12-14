package com.omar.voxa.report;

import com.omar.voxa.common.error.ImageNotFoundException;
import com.omar.voxa.common.error.MessageNotFoundException;
import com.omar.voxa.common.error.RateLimitedException;
import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.common.error.TokenKind;
import com.omar.voxa.report.dto.ReportResponse;
import java.sql.ResultSet;
import java.sql.SQLException;
import java.sql.Timestamp;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Reports of AI output (spec 010 AC1-AC4; Play AI-generated content policy, Apple 1.2). Owner-scoped: only an
 * assistant message in one of the user's conversations, or one of the user's images, can be reported; anything else is
 * the same 404 as an unknown id. One report per (user, message): a repeat answers the first report ({@code created}
 * false). New reports are capped per user and hour ({@link ReportProperties}).
 *
 * <p>The row stores references only. Logs carry ids, kind and reason, never the note or any message content.
 *
 * <p>Idempotency comes from locking the user row ({@code FOR NO KEY UPDATE}) and then looking for an earlier report,
 * not from {@code ON CONFLICT}: the V10 comment on {@code ux_content_reports_user_message} says "ON CONFLICT", but the
 * unique index is only the backstop. V10 is not edited, because a changed migration fails Flyway validation on
 * databases that already applied it (round-2 code review).
 *
 * <p>Deleting a conversation sets {@code message_id} and {@code image_id} to NULL (V10 {@code ON DELETE SET NULL}).
 * Such a report has nothing left to review; moderators dismiss it (docs/release.md, "Reviewing reports").
 */
@Service
@EnableConfigurationProperties(ReportProperties.class)
public class ReportService {

    private static final Logger log = LoggerFactory.getLogger(ReportService.class);
    private static final Duration RATE_WINDOW = Duration.ofHours(1);

    /** The stored report and whether this call created it (201) or found an earlier one (200). */
    public record Result(ReportResponse report, boolean created) {
    }

    private record Target(UUID messageId, UUID imageId, ReportKind kind) {
    }

    private final JdbcTemplate jdbc;
    private final Clock clock;
    private final ReportProperties properties;

    public ReportService(JdbcTemplate jdbc, Clock clock, ReportProperties properties) {
        this.jdbc = jdbc;
        this.clock = clock;
        this.properties = properties;
    }

    /** @throws MessageNotFoundException not an assistant message of this user's conversations */
    @Transactional
    public Result reportMessage(UUID userId, UUID messageId, ReportReason reason, String note) {
        List<Target> found = jdbc.query("SELECT m.id, i.id AS image_id, m.type FROM messages m "
                + "JOIN conversations c ON c.id = m.conversation_id LEFT JOIN images i ON i.message_id = m.id "
                + "WHERE m.id = ? AND c.user_id = ? AND m.role = 'ASSISTANT'",
                (rs, n) -> new Target(rs.getObject("id", UUID.class), rs.getObject("image_id", UUID.class),
                        "IMAGE".equals(rs.getString("type")) ? ReportKind.IMAGE : ReportKind.REPLY),
                messageId, userId);
        if (found.isEmpty()) {
            throw new MessageNotFoundException();
        }
        return report(userId, found.get(0), reason, note);
    }

    /** @throws ImageNotFoundException not one of this user's images (malformed ids too) */
    @Transactional
    public Result reportImage(UUID userId, String rawImageId, ReportReason reason, String note) {
        UUID imageId = parse(rawImageId).orElseThrow(ImageNotFoundException::new);
        List<Target> found = jdbc.query("SELECT message_id FROM images WHERE id = ? AND user_id = ?",
                (rs, n) -> new Target(rs.getObject("message_id", UUID.class), imageId, ReportKind.IMAGE),
                imageId, userId);
        if (found.isEmpty()) {
            throw new ImageNotFoundException();
        }
        return report(userId, found.get(0), reason, note);
    }

    private Result report(UUID userId, Target target, ReportReason reason, String note) {
        // Serialises this user's reports (the hourly cap is exact) without blocking the FK checks of running turns
        // (they take KEY SHARE, which NO KEY UPDATE does not conflict with).
        if (jdbc.queryForList("SELECT id FROM users WHERE id = ? FOR NO KEY UPDATE", UUID.class, userId).isEmpty()) {
            throw new TokenInvalidException(TokenKind.ACCESS);
        }
        Optional<ReportResponse> earlier = existing(userId, target.messageId());
        if (earlier.isPresent()) {
            log.info("Report {} repeated by user {}", earlier.get().id(), userId);
            return new Result(earlier.get(), false);
        }
        Instant now = clock.instant().truncatedTo(ChronoUnit.MICROS);
        requireUnderLimit(userId, now);
        UUID id = UUID.randomUUID();
        jdbc.update("INSERT INTO content_reports (id, user_id, message_id, image_id, kind, reason, note, created_at) "
                + "VALUES (?, ?, ?, ?, ?, ?, ?, ?)", id, userId, target.messageId(), target.imageId(),
                target.kind().name(), reason.name(), note, Timestamp.from(now));
        log.info("Report {} stored: user {}, {} {}, reason {}", id, userId, target.kind(), target.messageId(), reason);
        return new Result(new ReportResponse(id, target.kind(), reason, "OPEN", now), true);
    }

    private Optional<ReportResponse> existing(UUID userId, UUID messageId) {
        return jdbc.query("SELECT id, kind, reason, status, created_at FROM content_reports "
                + "WHERE user_id = ? AND message_id = ?", ReportService::row, userId, messageId).stream().findFirst();
    }

    private void requireUnderLimit(UUID userId, Instant now) {
        Instant since = now.minus(RATE_WINDOW);
        List<Timestamp> recent = jdbc.queryForList("SELECT created_at FROM content_reports WHERE user_id = ? AND "
                + "created_at > ? ORDER BY created_at LIMIT ?", Timestamp.class, userId, Timestamp.from(since),
                properties.maxPerHour());
        if (recent.size() >= properties.maxPerHour()) {
            log.info("Report refused for user {}: hourly limit reached", userId);
            throw new RateLimitedException(Duration.between(now, recent.get(0).toInstant().plus(RATE_WINDOW)));
        }
    }

    private static ReportResponse row(ResultSet rs, int n) throws SQLException {
        return new ReportResponse(rs.getObject("id", UUID.class), ReportKind.valueOf(rs.getString("kind")),
                ReportReason.valueOf(rs.getString("reason")), rs.getString("status"),
                rs.getTimestamp("created_at").toInstant());
    }

    private static Optional<UUID> parse(String rawId) {
        if (rawId == null || rawId.length() != 36) {
            return Optional.empty();
        }
        try {
            return Optional.of(UUID.fromString(rawId));
        } catch (IllegalArgumentException ex) {
            return Optional.empty();
        }
    }
}

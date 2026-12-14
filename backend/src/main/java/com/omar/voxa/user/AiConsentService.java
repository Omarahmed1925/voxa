package com.omar.voxa.user;

import com.omar.voxa.common.error.AiConsentRequiredException;
import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.common.error.TokenKind;
import java.time.Clock;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.List;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * First-use AI consent (spec 010 AC6-AC7, Apple 5.1.2(i)). The single check every AI entry point shares
 * ({@link com.omar.voxa.consent.RequiresAiConsent}): no consent to the current version, no provider call.
 *
 * <p>The consent text is versioned ({@link #CURRENT_VERSION}): raising it makes every user agree again, because
 * {@code aiConsent} is true only for a stored version at least the current one. Logs carry the user id only.
 */
@Service
public class AiConsentService {

    /** The version of the consent text the app shows (mobile {@code AiConsentText.version}). */
    public static final int CURRENT_VERSION = 1;

    private static final Logger log = LoggerFactory.getLogger(AiConsentService.class);

    private final JdbcTemplate jdbc;
    private final Clock clock;
    private final UserService userService;

    public AiConsentService(JdbcTemplate jdbc, Clock clock, UserService userService) {
        this.jdbc = jdbc;
        this.clock = clock;
        this.userService = userService;
    }

    /** Whether a stored version counts as consent today. */
    public static boolean isCurrent(Integer storedVersion) {
        return storedVersion != null && storedVersion >= CURRENT_VERSION;
    }

    /** @throws AiConsentRequiredException the user has not agreed to the current version (or no longer exists) */
    @Transactional(readOnly = true)
    public void require(UUID userId) {
        List<Integer> versions = jdbc.queryForList("SELECT ai_consent_version FROM users WHERE id = ?", Integer.class,
                userId);
        if (versions.isEmpty() || !isCurrent(versions.get(0))) {
            log.info("AI request refused for user {}: no AI consent", userId);
            throw new AiConsentRequiredException();
        }
    }

    /**
     * Records consent to {@code version} (validated to be the current one by the request). Idempotent: an agreement
     * to the same or a newer version keeps its first timestamp.
     *
     * @throws TokenInvalidException the user no longer exists
     */
    @Transactional
    public UserResponse agree(UUID userId, int version) {
        Instant now = clock.instant().truncatedTo(ChronoUnit.MICROS);
        int updated = jdbc.update("UPDATE users SET ai_consent_at = ?, ai_consent_version = ? WHERE id = ? AND "
                + "(ai_consent_version IS NULL OR ai_consent_version < ?)", java.sql.Timestamp.from(now), version,
                userId, version);
        if (updated == 1) {
            log.info("AI consent recorded for user {}: version {}", userId, version);
        }
        return userService.getCurrentUser(userId);
    }
}

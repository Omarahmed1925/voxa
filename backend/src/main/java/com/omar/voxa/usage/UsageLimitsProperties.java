package com.omar.voxa.usage;

import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;
import org.springframework.validation.annotation.Validated;

/**
 * {@code voxa.limits.*} (spec 008): per user per UTC day. Zero turns the kind off for everyone (every call answers
 * 429 DAILY_LIMIT_REACHED).
 *
 * @param chatPerDay                text replies a user can get per day ({@code /chat}, {@code /chat/stream}, text
 *                                  answers of {@code /assist})
 * @param imagePerDay               images a user can create per day ({@code /image}, image answers of {@code /assist})
 * @param maxConcurrentImagesPerUser paid image turns of one user running at once (job 007 carry-forward): a retry
 *                                  sent while the first call still runs is refused instead of paying for a second image
 * @param retentionDays             days a counter row is kept after its day (stage 9, 008 database LOW): only today's
 *                                  row decides a limit, so older rows are deleted once a day
 */
@Validated
@ConfigurationProperties("voxa.limits")
public record UsageLimitsProperties(
        @DefaultValue("30") @Min(0) @Max(100_000) int chatPerDay,
        @DefaultValue("5") @Min(0) @Max(100_000) int imagePerDay,
        @DefaultValue("1") @Min(1) @Max(10) int maxConcurrentImagesPerUser,
        @DefaultValue("30") @Min(1) @Max(3650) int retentionDays) {

    public int limit(UsageKind kind) {
        return kind == UsageKind.CHAT ? chatPerDay : imagePerDay;
    }
}

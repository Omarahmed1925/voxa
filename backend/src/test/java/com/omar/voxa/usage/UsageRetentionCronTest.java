package com.omar.voxa.usage;

import static org.assertj.core.api.Assertions.assertThat;

import java.time.LocalDateTime;
import org.junit.jupiter.api.Test;
import org.springframework.scheduling.support.CronExpression;

/** 009 carry-forward: the default retention schedule parses as @Scheduled reads it and runs at 00:17 UTC daily. */
class UsageRetentionCronTest {

    @Test
    void theDefaultRetentionCronRunsDailyAfterTheReset() {
        CronExpression cron = CronExpression.parse(UsageService.RETENTION_CRON);
        LocalDateTime midnight = LocalDateTime.of(2026, 12, 13, 0, 0);
        assertThat(cron.next(midnight)).isEqualTo(midnight.plusMinutes(17));
        assertThat(cron.next(midnight.plusMinutes(17))).isEqualTo(midnight.plusDays(1).plusMinutes(17));
        assertThat(UsageService.RETENTION_BATCH).isPositive();
    }
}

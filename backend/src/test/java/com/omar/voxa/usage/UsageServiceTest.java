package com.omar.voxa.usage;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyInt;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.omar.voxa.common.error.DailyLimitReachedException;
import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.support.MutableClock;
import java.time.Instant;
import java.time.LocalDate;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.dao.QueryTimeoutException;

/** Spec 008: the reserve/settle rules, the UTC day and reset, and AC6 (a failed give-back never fails a request). */
@ExtendWith(OutputCaptureExtension.class)
class UsageServiceTest {

    private static final UUID USER = UUID.randomUUID();

    private final UsageCounterRepository repository = mock(UsageCounterRepository.class);
    private final MutableClock clock = new MutableClock(Instant.parse("2026-12-05T23:00:00Z"));
    private final UsageService service = new UsageService(repository, new UsageLimitsProperties(30, 5, 1, 30), clock);

    @Test
    void aRefusedReserveIs429WithSecondsToTheNextUtcMidnight() {
        when(repository.reserve(any(), any(), any(), anyInt())).thenReturn(false);

        assertThatThrownBy(() -> service.reserve(USER, UsageKind.IMAGE))
                .isInstanceOfSatisfying(DailyLimitReachedException.class, ex -> {
                    assertThat(ex.retryAfterSeconds()).isEqualTo(3600);
                    assertThat(ex.resetsAt()).isEqualTo(Instant.parse("2026-12-06T00:00:00Z"));
                    assertThat(ex.kind()).isEqualTo("IMAGE");
                    assertThat(ex.retryAfterHeaderSeconds().getAsLong()).isEqualTo(3600);
                });
        verify(repository).reserve(USER, LocalDate.parse("2026-12-05"), UsageKind.IMAGE, 5);
    }

    @Test
    void theLastSecondOfTheDayStillRetriesAfterAtLeastOneSecondAndMidnightIsANewDay() {
        when(repository.reserve(any(), any(), any(), anyInt())).thenReturn(false, true);
        clock.set(Instant.parse("2026-12-05T23:59:59.500Z"));
        assertThatThrownBy(() -> service.reserve(USER, UsageKind.CHAT))
                .isInstanceOfSatisfying(DailyLimitReachedException.class,
                        ex -> assertThat(ex.retryAfterSeconds()).isEqualTo(1));

        clock.set(Instant.parse("2026-12-06T00:00:00Z"));
        service.reserve(USER, UsageKind.CHAT);
        verify(repository).reserve(USER, LocalDate.parse("2026-12-06"), UsageKind.CHAT, 30);
    }

    @Test
    void aZeroLimitRefusesWithoutAStatement() {
        UsageService off = new UsageService(repository, new UsageLimitsProperties(0, 0, 1, 30), clock);
        assertThatThrownBy(() -> off.reserve(USER, UsageKind.CHAT)).isInstanceOf(DailyLimitReachedException.class);
        verify(repository, never()).reserve(any(), any(), any(), anyInt());
    }

    @Test
    void settleGivesBackOnceUnlessKeptAndUsesTheDayOfTheReservation() {
        when(repository.reserve(any(), any(), any(), anyInt())).thenReturn(true);
        UsageService.Reservation failed = service.reserve(USER, UsageKind.CHAT);
        // The call crosses midnight: the unit goes back to the day it was taken from.
        clock.set(Instant.parse("2026-12-06T00:00:05Z"));
        service.settle(failed);
        service.settle(failed);
        verify(repository, times(1)).release(USER, LocalDate.parse("2026-12-05"), UsageKind.CHAT);

        UsageService.Reservation succeeded = service.reserve(USER, UsageKind.IMAGE);
        succeeded.keep();
        service.settle(succeeded);
        service.settle(null);
        verify(repository, never()).release(any(), any(), eq(UsageKind.IMAGE));
    }

    @Test
    void aFailedGiveBackIsLoggedWithAFixedLabelAndNeverThrows(CapturedOutput output) {
        when(repository.reserve(any(), any(), any(), anyInt())).thenReturn(true);
        doThrow(new QueryTimeoutException("SENTINEL-SQL-DETAIL")).when(repository).release(any(), any(), any());
        UsageService.Reservation reservation = service.reserve(USER, UsageKind.CHAT);

        service.settle(reservation);

        assertThat(output.getAll()).contains("Usage give-back failed for user " + USER + " (CHAT): "
                + "QueryTimeoutException").doesNotContain("SENTINEL-SQL-DETAIL");
    }

    @Test
    void aDeletedUserIsAnInvalidTokenNotA500() {
        when(repository.reserve(any(), any(), any(), anyInt())).thenThrow(new DataIntegrityViolationException("fk"));
        assertThatThrownBy(() -> service.reserve(USER, UsageKind.CHAT)).isInstanceOf(TokenInvalidException.class);
    }

    @Test
    void todayReadsWithoutWritingAndShowsLimits() {
        when(repository.find(USER, LocalDate.parse("2026-12-05"))).thenReturn(new UsageCounterRepository.Counts(12, 4));

        UsageService.Today today = service.today(USER);

        assertThat(today).isEqualTo(new UsageService.Today(LocalDate.parse("2026-12-05"),
                Instant.parse("2026-12-06T00:00:00Z"), 12, 30, 4, 5));
        service.requireAnyLeft(USER); // both left: passes
        when(repository.find(USER, LocalDate.parse("2026-12-05"))).thenReturn(new UsageCounterRepository.Counts(30, 4));
        service.requireAnyLeft(USER); // images left: passes
        when(repository.find(USER, LocalDate.parse("2026-12-05"))).thenReturn(new UsageCounterRepository.Counts(30, 5));
        assertThatThrownBy(() -> service.requireAnyLeft(USER))
                .isInstanceOfSatisfying(DailyLimitReachedException.class,
                        ex -> assertThat(ex.kind()).isEqualTo("CHAT"));
        verify(repository, never()).reserve(any(), any(), any(), anyInt());
    }
}

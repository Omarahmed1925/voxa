package com.omar.voxa.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.omar.voxa.security.JwtProperties;
import com.omar.voxa.support.MutableClock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HexFormat;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.dao.DataAccessResourceFailureException;

/**
 * Stage 9 round 2 (code review): when a later reservation in {@link LoginThrottle#begin} throws (a database error),
 * every row the attempt already reserved is released and the error is rethrown, so the request never counts as a
 * failed password.
 */
class LoginThrottleReservationErrorTest {

    /** Grants every reservation as the window's first attempt, and fails the n-th one. */
    private static final class FailingStore extends LoginFailureStore {
        private final int failOn;
        private int calls;
        final List<String> reserved = new ArrayList<>();
        final List<String> released = new ArrayList<>();

        FailingStore(int failOn) {
            super(null);
            this.failOn = failOn;
        }

        @Override
        public Integer reserve(byte[] emailHash, byte[] sourceHash, Instant now, Duration window, int maxFailures) {
            if (++calls == failOn) {
                throw new DataAccessResourceFailureException("database gone");
            }
            reserved.add(HexFormat.of().formatHex(sourceHash));
            return 1;
        }

        @Override
        public void release(byte[] emailHash, byte[] sourceHash) {
            released.add(HexFormat.of().formatHex(sourceHash));
        }

        @Override
        public Instant lockedUntil(byte[] emailHash, byte[] sourceHash, Instant now) {
            return null;
        }
    }

    private static LoginThrottle throttle(LoginFailureStore store) {
        return new LoginThrottle(LoginThrottleTest.DEFAULTS, new MutableClock(Instant.parse("2026-12-12T10:00:00Z")),
                store, new JwtProperties("x".repeat(48), Duration.ofMinutes(15), Duration.ofDays(30)));
    }

    /** 2: the network row fails; 3: the per-email total; 4: the distinct-network ceiling. */
    @ParameterizedTest
    @ValueSource(ints = {2, 3, 4})
    void aFailingReservationReleasesEveryRowAlreadyReservedAndRethrows(int failOn) {
        FailingStore store = new FailingStore(failOn);

        assertThatThrownBy(() -> throttle(store).begin("ann@example.com", "203.0.113.7"))
                .isInstanceOf(DataAccessResourceFailureException.class);

        assertThat(store.reserved).hasSize(failOn - 1);
        assertThat(store.released).containsExactlyInAnyOrderElementsOf(store.reserved);
    }

    @Test
    void aFailingPairReservationHasNothingToRelease() {
        FailingStore store = new FailingStore(1);

        assertThatThrownBy(() -> throttle(store).begin("ann@example.com", "203.0.113.7"))
                .isInstanceOf(DataAccessResourceFailureException.class);
        assertThat(store.released).isEmpty();
    }

    @Test
    void withoutAnErrorNothingIsReleasedAtTheStart() {
        FailingStore store = new FailingStore(99);

        throttle(store).begin("ann@example.com", "203.0.113.7");
        assertThat(store.reserved).hasSize(4);
        assertThat(store.released).isEmpty();
    }
}

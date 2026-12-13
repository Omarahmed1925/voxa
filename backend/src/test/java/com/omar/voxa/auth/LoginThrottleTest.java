package com.omar.voxa.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.omar.voxa.common.error.RateLimitedException;
import com.omar.voxa.support.MutableClock;
import java.time.Duration;
import java.time.Instant;
import java.util.HexFormat;
import org.junit.jupiter.api.Test;

/**
 * Spec 008 AC9, AC11: the in-memory per-address limit (window, expiry with a moved clock, buckets, the bound). The
 * per-email lockout is in Postgres and tested on the real path (AuthThrottleIntegrationTest,
 * AuthThrottleCapacityIntegrationTest).
 */
class LoginThrottleTest {

    static final AuthRateLimitProperties DEFAULTS = new AuthRateLimitProperties(5, Duration.ofMinutes(15),
            Duration.ofMinutes(15), 20, Duration.ofMinutes(15), 10_000, 100, 4, 10, 20);

    private final MutableClock clock = new MutableClock(Instant.parse("2026-12-05T10:00:00Z"));
    private final IpRateLimiter limiter = new IpRateLimiter(DEFAULTS, clock);

    private static long retryAfter(Throwable thrown) {
        return ((RateLimitedException) thrown).retryAfterSeconds();
    }

    private static String key(String ip) {
        return IpRateLimiter.buckets(ip, 20, 100).get(0).key();
    }

    @Test
    void theEmailKeyDerivationIsHkdfSha256() {
        // RFC 5869 test case 1 (first 32 bytes of the OKM).
        byte[] ikm = HexFormat.of().parseHex("0b".repeat(22));
        byte[] salt = HexFormat.of().parseHex("000102030405060708090a0b0c");
        byte[] info = HexFormat.of().parseHex("f0f1f2f3f4f5f6f7f8f9");
        assertThat(HexFormat.of().formatHex(LoginThrottle.hkdf32(salt, ikm, info)))
                .isEqualTo("3cb25f25faacd57a90434f64d0362f2a2d2d0a90cf1a5a4c5db02d56ecc4c5bf");
        // Another secret, another key.
        assertThat(LoginThrottle.emailKey("secret-one-secret-one-secret-one-0"))
                .hasSize(32)
                .isNotEqualTo(LoginThrottle.emailKey("secret-two-secret-two-secret-two-0"));
    }

    /** Stage 9: the lockout source is the finest bucket (an IPv4 address, or an IPv6 /64). */
    @Test
    void theLockoutSourceIsTheIpv4AddressOrTheIpv6Slash64() {
        assertThat(IpRateLimiter.sourceKey("192.0.2.7")).isEqualTo("v4:192.0.2.7");
        assertThat(IpRateLimiter.sourceKey("::ffff:192.0.2.7")).isEqualTo("v4:192.0.2.7");
        assertThat(IpRateLimiter.sourceKey("2001:db8:1:2::1")).isEqualTo("v6/64:20010db800010002");
        assertThat(IpRateLimiter.sourceKey("2001:db8:1:2:ffff::9")).isEqualTo("v6/64:20010db800010002");
        assertThat(IpRateLimiter.sourceKey("2001:db8:1:3::1")).isNotEqualTo(IpRateLimiter.sourceKey("2001:db8:1:2::1"));
        assertThat(IpRateLimiter.sourceKey(null)).isEqualTo("raw:null");
    }

    @Test
    void theNetworkIsTheIpv4Slash24OrTheIpv6Slash48() {
        assertThat(IpRateLimiter.networkKey("192.0.2.7")).isEqualTo("v4/24:192.0.2");
        assertThat(IpRateLimiter.networkKey("::ffff:192.0.2.200")).isEqualTo("v4/24:192.0.2");
        assertThat(IpRateLimiter.networkKey("192.0.3.7")).isNotEqualTo(IpRateLimiter.networkKey("192.0.2.7"));
        assertThat(IpRateLimiter.networkKey("2001:db8:1:2::1")).isEqualTo("v6/48:20010db80001");
        assertThat(IpRateLimiter.networkKey("2001:db8:1:ffff::1")).isEqualTo("v6/48:20010db80001");
        assertThat(IpRateLimiter.networkKey("localhost")).isEqualTo("raw:localhost");
    }

    @Test
    void theNetworkLimitMayNotBeBelowThePerSourceLimit() {
        assertThatThrownBy(() -> new AuthRateLimitProperties(5, Duration.ofMinutes(15), Duration.ofMinutes(15), 20,
                Duration.ofMinutes(15), 10_000, 100, 4, 4, 20)).isInstanceOf(IllegalArgumentException.class);
        assertThatThrownBy(() -> new AuthRateLimitProperties(5, Duration.ofMinutes(15), Duration.ofMinutes(15), 20,
                Duration.ofMinutes(15), 10_000, 100, 4, 10, 4)).isInstanceOf(IllegalArgumentException.class);
    }

    @Test
    void anExpiredWindowIsEvictedBeforeALiveOneWhileTheFullPurgeIsThrottled() {
        IpRateLimiter three = new IpRateLimiter(new AuthRateLimitProperties(5, Duration.ofMinutes(15),
                Duration.ofMinutes(15), 20, Duration.ofMinutes(15), 3, 100, 4, 10, 20), clock);
        for (int i = 0; i < 3; i++) {
            three.attempt("10.0.0.1"); // A: 3 attempts, expires at 10:15
        }
        clock.set(Instant.parse("2026-12-05T10:10:00Z"));
        three.attempt("10.0.0.2"); // B: 1
        three.attempt("10.0.0.3"); // C: 2
        three.attempt("10.0.0.3");
        clock.set(Instant.parse("2026-12-05T10:14:59.500Z"));
        three.attempt("10.0.0.4"); // full: the purge pass runs (nothing expired), B (fewest) makes room for D

        // 10:15:00.200: A has expired, but the next full purge is not due before 10:15:00.500.
        clock.set(Instant.parse("2026-12-05T10:15:00.200Z"));
        three.attempt("10.0.0.5"); // E: the expired A is the victim, not the live D (1 attempt, the fewest)

        assertThat(three.trackedWindows()).isEqualTo(3);
        for (int i = 0; i < 19; i++) {
            three.attempt("10.0.0.4"); // D keeps its window: 20 attempts in total
        }
        assertThatThrownBy(() -> three.attempt("10.0.0.4")).isInstanceOf(RateLimitedException.class);
    }

    @Test
    void theScheduledPurgeRemovesOnlyExpiredWindows() {
        limiter.attempt("10.0.0.1");
        limiter.attempt("2001:db8:1:2::1");
        clock.set(Instant.parse("2026-12-05T10:10:00Z"));
        limiter.attempt("10.0.0.2");
        int before = limiter.trackedWindows();

        clock.set(Instant.parse("2026-12-05T10:16:00Z"));
        int removed = limiter.purgeExpired(clock.instant());

        assertThat(removed).isEqualTo(before - 1);
        assertThat(limiter.trackedWindows()).isEqualTo(1); // only 10.0.0.2's window is still open
    }

    @Test
    void anAddressGetsTwentyAttemptsPerWindow() {
        for (int i = 0; i < 20; i++) {
            limiter.attempt("10.0.0.1");
        }
        assertThatThrownBy(() -> limiter.attempt("10.0.0.1"))
                .isInstanceOf(RateLimitedException.class)
                .satisfies(thrown -> assertThat(retryAfter(thrown)).isEqualTo(900));
        assertThatCode(() -> limiter.attempt("10.0.0.2")).doesNotThrowAnyException();

        clock.advance(Duration.ofMinutes(15));
        assertThatCode(() -> limiter.attempt("10.0.0.1")).doesNotThrowAnyException();
    }

    @Test
    void ipv4InsideIpv6CountsAsThatIpv4Address() {
        assertThat(key("192.0.2.7")).isEqualTo("v4:192.0.2.7");
        assertThat(key("::ffff:192.0.2.7")).isEqualTo("v4:192.0.2.7");
        assertThat(key("::ffff:c000:207")).isEqualTo("v4:192.0.2.7");
        assertThat(key("::192.0.2.7")).isEqualTo("v4:192.0.2.7");
        assertThat(key("64:ff9b::192.0.2.7")).isEqualTo("v4:192.0.2.7");
        assertThat(key("192.0.2.8")).isNotEqualTo(key("192.0.2.7"));
        // Loopback and unspecified are not IPv4 clients.
        assertThat(key("::1")).startsWith("v6/48:");
        // Not a literal: its own key, never resolved.
        assertThat(key("localhost")).isEqualTo("raw:localhost");
        assertThat(key("999.1.1.1")).isEqualTo("raw:999.1.1.1");
        assertThat(key("2001:db8::zz")).isEqualTo("raw:2001:db8::zz");

        for (int i = 0; i < 10; i++) {
            limiter.attempt("192.0.2.7");
            limiter.attempt("::ffff:192.0.2.7");
        }
        assertThatThrownBy(() -> limiter.attempt("192.0.2.7")).isInstanceOf(RateLimitedException.class);
        assertThatCode(() -> limiter.attempt("192.0.2.8")).doesNotThrowAnyException();
    }

    @Test
    void ipv6CountsPerSlash64AndRotatingSlash64sInsideOneSlash48IsLimited() {
        assertThat(IpRateLimiter.buckets("2001:db8:1:2::1", 20, 100)).extracting(IpRateLimiter.Bucket::key)
                .containsExactly("v6/48:20010db80001", "v6/64:20010db800010002");
        for (int i = 0; i < 20; i++) {
            limiter.attempt("2001:db8:1:2::" + Integer.toHexString(i + 1));
        }
        assertThatThrownBy(() -> limiter.attempt("2001:db8:1:2:ffff::1")).isInstanceOf(RateLimitedException.class);

        // Another /64 of the same /48 starts fresh, but the /48 allows 100 in total.
        int allowed = 0;
        for (int net = 3; net < 40; net++) {
            for (int i = 0; i < 20; i++) {
                try {
                    limiter.attempt("2001:db8:1:" + Integer.toHexString(net) + "::" + Integer.toHexString(i + 1));
                    allowed++;
                } catch (RateLimitedException e) {
                    // the /48 (or the /64) is used up
                }
            }
        }
        // The refused 21st attempt above counted in the /48 too.
        assertThat(allowed).isEqualTo(100 - 21);
        assertThatCode(() -> limiter.attempt("2001:db8:2::1")).doesNotThrowAnyException();
    }

    @Test
    void whenFullTheFewestAttemptsGoFirstNeverAWindowAtItsLimit() {
        IpRateLimiter small = new IpRateLimiter(new AuthRateLimitProperties(5, Duration.ofMinutes(15),
                Duration.ofMinutes(15), 3, Duration.ofMinutes(15), 10, 100, 4, 10, 20), clock);
        for (int i = 0; i < 3; i++) {
            small.attempt("10.0.0.1"); // at its limit
        }
        for (int i = 0; i < 5_000; i++) {
            small.attempt("10.1." + (i / 250) + "." + (i % 250)); // one attempt each: evictable
        }
        assertThat(small.trackedWindows()).isEqualTo(10);
        // The address at its limit was never dropped.
        assertThatThrownBy(() -> small.attempt("10.0.0.1")).isInstanceOf(RateLimitedException.class);
        assertThatCode(() -> small.attempt("192.0.2.1")).doesNotThrowAnyException();
    }

    @Test
    void aBrandNewAddressIsNeverRefusedEvenWhenEveryWindowIsAtItsLimit() {
        IpRateLimiter small = new IpRateLimiter(new AuthRateLimitProperties(5, Duration.ofMinutes(15),
                Duration.ofMinutes(15), 1, Duration.ofMinutes(15), 10, 100, 4, 10, 20), clock);
        for (int i = 0; i < 10; i++) {
            small.attempt("10.0.0." + i); // each at its limit (1)
        }
        assertThatCode(() -> small.attempt("192.0.2.1")).doesNotThrowAnyException();
        assertThat(small.trackedWindows()).isEqualTo(10);
        // The oldest window was the one dropped; the newest ones still hold.
        assertThatThrownBy(() -> small.attempt("10.0.0.9")).isInstanceOf(RateLimitedException.class);
    }

    @Test
    void oneSlash48HoldsAtMost64Slash64WindowsAndARefusingSlash48CountsNothingElse() {
        IpRateLimiter limiter48 = new IpRateLimiter(new AuthRateLimitProperties(5, Duration.ofMinutes(15),
                Duration.ofMinutes(15), 20, Duration.ofMinutes(15), 10_000, 100, 4, 10, 20), clock);
        for (int net = 0; net < 90; net++) {
            limiter48.attempt("2001:db8:5:" + Integer.toHexString(net) + "::1");
        }
        assertThat(limiter48.trackedWindows()).isEqualTo(1 + IpRateLimiter.MAX_64_PER_48);
        for (int i = 0; i < 10; i++) {
            limiter48.attempt("2001:db8:5:ffff::" + Integer.toHexString(i + 1));
        }
        // The /48 is at 100: the next attempt is refused before any /64 is created or counted.
        int before = limiter48.trackedWindows();
        assertThatThrownBy(() -> limiter48.attempt("2001:db8:5:abcd::1")).isInstanceOf(RateLimitedException.class);
        assertThat(limiter48.trackedWindows()).isEqualTo(before);
    }
}

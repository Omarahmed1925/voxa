package com.omar.voxa.auth;

import com.omar.voxa.common.error.RateLimitedException;
import com.omar.voxa.security.JwtProperties;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * Password-guessing protection (spec 008 AC9-AC11, final design after the security review).
 * <ul>
 *   <li><b>Per email, in Postgres</b> ({@link LoginFailureStore}, table {@code login_failures}): keyed on an HMAC-SHA-256
 *       of the submitted normalized email (key derived from the JWT secret with HKDF, so a database dump alone cannot
 *       confirm a guessed email), for every email whether or not an account exists (no enumeration). Each
 *       password check first takes an {@link Attempt} with {@link #begin}: one atomic upsert counts it as a failure in
 *       advance and refuses it when the email is locked or its window already holds {@code maxFailures} attempts, so
 *       parallel guesses cannot outrun the lock. A wrong password keeps the count and locks the email for
 *       {@code lockDuration} at {@code maxFailures}; every attempt then answers 429 RATE_LIMITED, even with the right
 *       password, without checking it. A success deletes the row. Nothing is held in memory, so there is no capacity
 *       an attacker can exhaust or evict. Account deletion's password check shares this state.</li>
 *   <li><b>Per client address, in memory</b> ({@link IpRateLimiter}): defence in depth for login and register.</li>
 * </ul>
 * Expired rows are deleted on a schedule. Time comes from the injectable {@link Clock}. Logs carry fixed labels only:
 * never the email, its hash or the IP.
 */
@Component
@EnableConfigurationProperties(AuthRateLimitProperties.class)
public class LoginThrottle {

    private static final Logger log = LoggerFactory.getLogger(LoginThrottle.class);

    /** The wait for an email whose allowed attempts are all in progress right now (they settle within seconds). */
    static final Duration IN_FLIGHT_WAIT = Duration.ofSeconds(1);

    /**
     * One reserved password check of one email. Settle it with {@link #failed} or {@link #succeeded}; {@link #close}
     * gives back an unsettled one (an unexpected error) without counting it. Use with try-with-resources.
     */
    public static final class Attempt implements AutoCloseable {

        private final LoginThrottle throttle;
        private final byte[] emailHash;
        private boolean settled;

        Attempt(LoginThrottle throttle, byte[] emailHash) {
            this.throttle = throttle;
            this.emailHash = emailHash;
        }

        /** A wrong password (or an unknown email); locks the email at the threshold. */
        public void failed() {
            if (settle()) {
                throttle.failed(emailHash);
            }
        }

        /** The right password: that email's failures are forgotten. */
        public void succeeded() {
            if (settle()) {
                throttle.store.clear(emailHash);
            }
        }

        @Override
        public void close() {
            if (settle()) {
                throttle.store.release(emailHash);
            }
        }

        private synchronized boolean settle() {
            if (settled) {
                return false;
            }
            settled = true;
            return true;
        }
    }

    private final AuthRateLimitProperties properties;
    private final Clock clock;
    private final LoginFailureStore store;
    private final IpRateLimiter ips;
    private final SecretKeySpec emailKey;

    public LoginThrottle(AuthRateLimitProperties properties, Clock clock, LoginFailureStore store,
            JwtProperties jwt) {
        this.properties = properties;
        this.clock = clock;
        this.store = store;
        this.emailKey = new SecretKeySpec(emailKey(jwt.secret()), HMAC);
        this.ips = new IpRateLimiter(properties, clock);
    }

    /**
     * Counts one login or register attempt of {@code ip}.
     *
     * @throws RateLimitedException a bucket of that address used up its attempts in this window
     */
    public void attemptFromIp(String ip) {
        ips.attempt(ip);
    }

    /**
     * Reserves one password check of {@code email} (normalized), atomically with the lock check.
     *
     * @throws RateLimitedException the email is locked, or its allowed attempts are all in progress
     */
    public Attempt begin(String email) {
        byte[] hash = hash(email);
        Instant now = clock.instant();
        if (store.reserve(hash, now, properties.failureWindow(), properties.maxFailures())) {
            return new Attempt(this, hash);
        }
        Instant lockedUntil = store.lockedUntil(hash, now);
        if (lockedUntil != null) {
            log.info("Auth attempt throttled: account locked");
            throw new RateLimitedException(Duration.between(now, lockedUntil));
        }
        log.info("Auth attempt throttled: attempts in progress");
        throw new RateLimitedException(IN_FLIGHT_WAIT);
    }

    private void failed(byte[] hash) {
        Instant now = clock.instant();
        if (store.lockIfReached(hash, properties.maxFailures(), now.plus(properties.lockDuration()))) {
            log.info("Account locked after {} failed attempts", properties.maxFailures());
        }
    }

    /**
     * Deletes lockout rows whose window and lock have ended (they would reset on the next attempt anyway), and expired
     * per-address windows.
     */
    @Scheduled(fixedDelayString = "${voxa.auth.rate-limit.cleanup-interval-ms:600000}",
            initialDelayString = "${voxa.auth.rate-limit.cleanup-interval-ms:600000}")
    public void deleteExpired() {
        Duration longest = properties.failureWindow().compareTo(properties.lockDuration()) > 0
                ? properties.failureWindow() : properties.lockDuration();
        ips.purgeExpired(clock.instant());
        int deleted = store.deleteExpired(clock.instant(), longest);
        if (deleted > 0) {
            log.debug("Login lockout cleanup removed {} rows", deleted);
        }
    }

    private static final String HMAC = "HmacSHA256";

    /** HKDF salt and info (RFC 5869): this key is only ever used for the lockout table. */
    private static final byte[] HKDF_SALT = "voxa/login-failures".getBytes(StandardCharsets.UTF_8);
    private static final byte[] HKDF_INFO = "email-key/v1".getBytes(StandardCharsets.UTF_8);

    /**
     * The lockout key: HMAC-SHA-256 of the normalized email under a server-side key, so no email is stored in clear
     * and a dump of {@code login_failures} alone cannot confirm a guessed email. A new JWT secret gives new keys; the
     * old rows then match nothing and expire within the window.
     */
    byte[] hash(String email) {
        return hmac(emailKey, email.getBytes(StandardCharsets.UTF_8));
    }

    /** HKDF-SHA-256 (RFC 5869) of the JWT secret: extract, then one block of expand (32 bytes). */
    static byte[] emailKey(String secret) {
        return hkdf32(HKDF_SALT, secret.getBytes(StandardCharsets.UTF_8), HKDF_INFO);
    }

    /** The first 32 bytes of HKDF-SHA-256 (RFC 5869): {@code T(1)} of expand after extract. */
    static byte[] hkdf32(byte[] salt, byte[] ikm, byte[] info) {
        byte[] prk = hmac(new SecretKeySpec(salt, HMAC), ikm);
        byte[] block = new byte[info.length + 1];
        System.arraycopy(info, 0, block, 0, info.length);
        block[info.length] = 1;
        return hmac(new SecretKeySpec(prk, HMAC), block);
    }

    private static byte[] hmac(SecretKeySpec key, byte[] data) {
        try {
            Mac mac = Mac.getInstance(HMAC);
            mac.init(key);
            return mac.doFinal(data);
        } catch (GeneralSecurityException e) {
            throw new IllegalStateException("HmacSHA256 is always available", e);
        }
    }

    /** Tracked address windows (tests: the bound). */
    int trackedIps() {
        return ips.trackedWindows();
    }
}

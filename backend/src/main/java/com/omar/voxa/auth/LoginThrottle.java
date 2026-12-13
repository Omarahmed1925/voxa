package com.omar.voxa.auth;

import com.omar.voxa.common.error.RateLimitedException;
import com.omar.voxa.security.JwtProperties;
import java.nio.charset.StandardCharsets;
import java.security.GeneralSecurityException;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import javax.crypto.Mac;
import javax.crypto.spec.SecretKeySpec;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.scheduling.annotation.Scheduled;
import org.springframework.stereotype.Component;

/**
 * Password-guessing protection (spec 008 AC9-AC11; per-source, per-network and known-good sources added in stage 9
 * after the security review of the targeted lockout DoS). All lockout state is in Postgres ({@link LoginFailureStore}).
 * <ul>
 *   <li><b>Per (email, client source)</b>, the source being an IPv4 address or an IPv6 /64
 *       ({@link IpRateLimiter#sourceKey}): {@code maxFailures} wrong passwords lock only that pair for
 *       {@code lockDuration}. Knowing someone's email no longer locks them out from everywhere.</li>
 *   <li><b>Per (email, client network)</b>, an IPv4 /24 or an IPv6 /48 ({@link IpRateLimiter#networkKey}):
 *       {@code networkMaxFailures} lock that pair, so the many addresses of one network cannot farm guesses.</li>
 *   <li><b>Per email, two ceilings</b>: the number of distinct networks that tried it in the window (a network counts
 *       once, with its first attempt; {@code emailMaxNetworks}), and the total of attempts from all sources (every
 *       attempt counts; {@code emailMaxFailures}). Either one locks the email for every source except
 *       <b>known-good</b> ones, so distributed guessing stops however the attempts are spread.</li>
 *   <li><b>Known-good sources</b> ({@code login_known_sources}): a successful login remembers its source for that
 *       email (the newest {@link #KNOWN_SOURCES_MAX}, for {@link #KNOWN_SOURCE_TTL}). A known-good source with no
 *       failures of its own in the window may log in while the network or per-email lock holds; its own pair lock
 *       always applies. Residual risk, accepted: a distributed attacker can block logins from <em>new</em> sources of
 *       one account for one lock period; the owner's usual devices still get in, and nobody gets more guesses.</li>
 *   <li>All keys are HMACs (keys derived from the JWT secret with HKDF) of the submitted normalized email, for every
 *       email whether or not an account exists, and of the source or network, so no email or address is stored in
 *       clear and known and unknown emails behave the same: the known-good lookup runs for every refused attempt and
 *       finds rows only for sources that already logged in to that account. Each password check first takes an
 *       {@link Attempt} with {@link #begin}: atomic upserts count it as a failure in advance and refuse it when a row
 *       is locked or full, so parallel guesses cannot outrun a lock. A locked attempt answers 429 RATE_LIMITED, even
 *       with the right password, without checking it. Account deletion's password check shares this state.</li>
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

    /** Known-good sources remembered per email (the oldest is dropped). */
    static final int KNOWN_SOURCES_MAX = 5;
    /** How long a known-good source stays known after its last successful login. */
    static final Duration KNOWN_SOURCE_TTL = Duration.ofDays(30);

    /**
     * One reserved password check of one email from one source. Settle it with {@link #failed} or {@link #succeeded};
     * {@link #close} gives back an unsettled one (an unexpected error) without counting it. Use with
     * try-with-resources.
     */
    public static final class Attempt implements AutoCloseable {

        private final LoginThrottle throttle;
        private final byte[] emailHash;
        private final byte[] sourceHash;
        private final byte[] networkHash;
        /**
         * The shared rows (network, per-email total, per-email networks) this attempt counted on; none when a
         * known-good source passed a lock.
         */
        private final List<byte[]> counted;
        private boolean settled;

        Attempt(LoginThrottle throttle, byte[] emailHash, byte[] sourceHash, byte[] networkHash, List<byte[]> counted) {
            this.throttle = throttle;
            this.emailHash = emailHash;
            this.sourceHash = sourceHash;
            this.networkHash = networkHash;
            this.counted = counted;
        }

        /** A wrong password (or an unknown email); locks a pair, the network or the email at its threshold. */
        public void failed() {
            if (settle()) {
                throttle.failed(emailHash, sourceHash, networkHash);
            }
        }

        /**
         * The right password: the failures of this (email, source) pair are forgotten, this attempt is un-counted on
         * the network and per-email rows, and the source becomes known-good for the email.
         */
        public void succeeded() {
            if (settle()) {
                throttle.store.clear(emailHash, sourceHash);
                giveBackShared();
                throttle.store.rememberSuccess(emailHash, sourceHash, throttle.clock.instant(), KNOWN_SOURCES_MAX);
            }
        }

        @Override
        public void close() {
            if (settle()) {
                throttle.store.release(emailHash, sourceHash);
                giveBackShared();
            }
        }

        private void giveBackShared() {
            for (byte[] row : counted) {
                throttle.store.release(emailHash, row);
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
    private final SecretKeySpec sourceKey;
    /** The source hash of the per-email total row (a fixed keyed value, never a real source's hash). */
    private final byte[] totalHash;

    public LoginThrottle(AuthRateLimitProperties properties, Clock clock, LoginFailureStore store,
            JwtProperties jwt) {
        this.properties = properties;
        this.clock = clock;
        this.store = store;
        this.emailKey = new SecretKeySpec(emailKey(jwt.secret()), HMAC);
        this.sourceKey = new SecretKeySpec(hkdf32(HKDF_SALT, jwt.secret().getBytes(StandardCharsets.UTF_8),
                HKDF_SOURCE_INFO), HMAC);
        this.totalHash = hmac(sourceKey, "total:all-sources".getBytes(StandardCharsets.UTF_8));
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
     * Reserves one password check of {@code email} (normalized) from {@code clientIp}, atomically with the lock checks:
     * the (email, source) pair, then the (email, network) pair, then the per-email ceiling. A known-good source with no
     * failures of its own passes the network and per-email locks.
     *
     * @throws RateLimitedException a pair or the email is locked, or its allowed attempts are all in progress
     */
    public Attempt begin(String email, String clientIp) {
        byte[] emailHash = hash(email);
        byte[] sourceHash = sourceHash(clientIp);
        byte[] networkHash = networkHash(clientIp);
        Instant now = clock.instant();
        Duration window = properties.failureWindow();

        Integer pair = store.reserve(emailHash, sourceHash, now, window, properties.maxFailures());
        if (pair == null) {
            throw refused(emailHash, sourceHash, now, "for this source");
        }
        boolean cleanSource = pair == 1;
        List<byte[]> counted = new ArrayList<>(3);
        byte[] refusedBy = null;
        String label = null;
        try {
            Integer network = store.reserve(emailHash, networkHash, now, window, properties.networkMaxFailures());
            if (network == null) {
                refusedBy = networkHash;
                label = "for this network";
            } else {
                counted.add(networkHash);
                if (store.reserve(emailHash, totalHash, now, window, properties.emailMaxFailures()) == null) {
                    refusedBy = totalHash;
                    label = "for new sources";
                } else {
                    counted.add(totalHash);
                    if (network == 1) {
                        // The network's first attempt in this window: it counts once toward the distinct-network
                        // ceiling.
                        if (store.reserve(emailHash, LoginFailureStore.EMAIL_WIDE, now, window,
                                properties.emailMaxNetworks()) == null) {
                            refusedBy = LoginFailureStore.EMAIL_WIDE;
                            label = "for new sources";
                        } else {
                            counted.add(LoginFailureStore.EMAIL_WIDE);
                        }
                    } else if (store.lockedUntil(emailHash, LoginFailureStore.EMAIL_WIDE, now) != null) {
                        refusedBy = LoginFailureStore.EMAIL_WIDE;
                        label = "for new sources";
                    }
                }
            }
        } catch (RuntimeException e) {
            // A database error part-way: give back every row this attempt already reserved, so a failed request
            // never counts as a failed password (round-2 code review).
            releaseAfterError(emailHash, sourceHash, counted, e);
            throw e;
        }
        if (refusedBy != null) {
            return bypassOrRefuse(emailHash, sourceHash, networkHash, cleanSource, counted, now, refusedBy, label);
        }
        return new Attempt(this, emailHash, sourceHash, networkHash, counted);
    }

    private void releaseAfterError(byte[] emailHash, byte[] sourceHash, List<byte[]> counted, RuntimeException cause) {
        List<byte[]> rows = new ArrayList<>(counted);
        rows.add(sourceHash);
        for (byte[] row : rows) {
            try {
                store.release(emailHash, row);
            } catch (RuntimeException releaseError) {
                cause.addSuppressed(releaseError);
            }
        }
    }

    /**
     * A network or per-email refusal: what this attempt counted on shared rows is given back; then a known-good source
     * with no failures of its own goes on (counted only on its pair), and anything else is refused. The known-good
     * lookup runs either way, so the work done is the same for known and unknown emails.
     */
    private Attempt bypassOrRefuse(byte[] emailHash, byte[] sourceHash, byte[] networkHash, boolean cleanSource,
            List<byte[]> counted, Instant now, byte[] refusedBy, String label) {
        for (byte[] row : counted) {
            store.release(emailHash, row);
        }
        boolean known = store.knownSource(emailHash, sourceHash, now.minus(KNOWN_SOURCE_TTL));
        if (known && cleanSource) {
            log.info("Auth attempt from a known-good source allowed while the account is locked {}", label);
            return new Attempt(this, emailHash, sourceHash, networkHash, List.of());
        }
        store.release(emailHash, sourceHash);
        throw refused(emailHash, refusedBy, now, label);
    }

    private RateLimitedException refused(byte[] emailHash, byte[] rowHash, Instant now, String label) {
        Instant lockedUntil = store.lockedUntil(emailHash, rowHash, now);
        if (lockedUntil != null) {
            log.info("Auth attempt throttled: account locked {}", label);
            return new RateLimitedException(Duration.between(now, lockedUntil));
        }
        log.info("Auth attempt throttled: attempts in progress");
        return new RateLimitedException(IN_FLIGHT_WAIT);
    }

    private void failed(byte[] emailHash, byte[] sourceHash, byte[] networkHash) {
        Instant lockedUntil = clock.instant().plus(properties.lockDuration());
        if (store.lockIfReached(emailHash, sourceHash, properties.maxFailures(), lockedUntil)) {
            log.info("Account locked for one source after {} failed attempts", properties.maxFailures());
        }
        if (store.lockIfReached(emailHash, networkHash, properties.networkMaxFailures(), lockedUntil)) {
            log.info("Account locked for one network after {} failed attempts", properties.networkMaxFailures());
        }
        if (store.lockIfReached(emailHash, LoginFailureStore.EMAIL_WIDE, properties.emailMaxNetworks(),
                lockedUntil)) {
            log.warn("Account locked for new sources after failures from {} networks", properties.emailMaxNetworks());
        }
        if (store.lockIfReached(emailHash, totalHash, properties.emailMaxFailures(), lockedUntil)) {
            log.warn("Account locked for new sources after {} failed attempts", properties.emailMaxFailures());
        }
    }

    /** Account deletion: the known-good sources of {@code email} are forgotten with the account. */
    public void forgetAccount(String email) {
        store.forgetSources(hash(email));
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
        deleted += store.deleteExpiredSources(clock.instant().minus(KNOWN_SOURCE_TTL));
        if (deleted > 0) {
            log.debug("Login lockout cleanup removed {} rows", deleted);
        }
    }

    private static final String HMAC = "HmacSHA256";

    /** HKDF salt and info (RFC 5869): this key is only ever used for the lockout table. */
    private static final byte[] HKDF_SALT = "voxa/login-failures".getBytes(StandardCharsets.UTF_8);
    private static final byte[] HKDF_INFO = "email-key/v1".getBytes(StandardCharsets.UTF_8);
    private static final byte[] HKDF_SOURCE_INFO = "source-key/v1".getBytes(StandardCharsets.UTF_8);

    /**
     * The lockout key: HMAC-SHA-256 of the normalized email under a server-side key, so no email is stored in clear
     * and a dump of {@code login_failures} alone cannot confirm a guessed email. A new JWT secret gives new keys; the
     * old rows then match nothing and expire within the window.
     */
    byte[] hash(String email) {
        return hmac(emailKey, email.getBytes(StandardCharsets.UTF_8));
    }

    /** The keyed hash of the client source of {@code clientIp} (an IPv4 address or an IPv6 /64). */
    byte[] sourceHash(String clientIp) {
        return hmac(sourceKey, IpRateLimiter.sourceKey(clientIp).getBytes(StandardCharsets.UTF_8));
    }

    /** The keyed hash of the client network of {@code clientIp} (an IPv4 /24 or an IPv6 /48). */
    byte[] networkHash(String clientIp) {
        return hmac(sourceKey, IpRateLimiter.networkKey(clientIp).getBytes(StandardCharsets.UTF_8));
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

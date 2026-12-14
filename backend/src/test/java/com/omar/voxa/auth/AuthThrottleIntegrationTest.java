package com.omar.voxa.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.clearInvocations;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.support.ApiTestClient;
import com.omar.voxa.support.ApiTestClient.Account;
import com.omar.voxa.support.ApiTestClient.Reply;
import com.omar.voxa.support.MutableClock;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.TestPropertySource;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.context.bean.override.convention.TestBean;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;

/**
 * Spec 008 AC9-AC11 over real HTTP against Postgres, with the real limits (5 failures, 15 min lock, 20 attempts per
 * IP) and a hand-moved clock. Each test uses its own client address through the trusted proxy header, so the per-IP
 * counts of different tests never mix; one test proves an untrusted X-Forwarded-For changes nothing.
 */
@TestPropertySource(properties = {
        "voxa.auth.rate-limit.ip-max-attempts=20",
        "voxa.auth.rate-limit.ip48-max-attempts=1000",
        "voxa.auth.trusted-proxy-header=X-Real-IP"})
class AuthThrottleIntegrationTest extends PostgresIntegrationTestBase {

    private static final String PASSWORD = "throttle-pass-8";
    private static final MutableClock CLOCK = new MutableClock(Instant.parse("2026-12-05T10:00:00Z"), true);

    @TestBean
    private Clock clock;

    static Clock clock() {
        return CLOCK;
    }

    @LocalServerPort
    private int port;

    @Autowired
    private ObjectMapper objectMapper;

    @MockitoSpyBean
    private PasswordEncoder passwordEncoder;

    @Autowired
    private LoginThrottle throttle;

    @Autowired
    private JdbcTemplate jdbc;

    private ApiTestClient api;
    private String ip;

    @BeforeEach
    void setUp() {
        api = new ApiTestClient(port, objectMapper);
        // A fresh address per test (the per-IP window is long).
        ip = "198.51." + (int) (Math.random() * 250) + "." + (int) (Math.random() * 250);
    }

    private Map<String, String> from(String address) {
        return Map.of("X-Real-IP", address);
    }

    private Reply login(String email, String password) throws Exception {
        return loginFrom(ip, email, password);
    }

    private Reply loginFrom(String address, String email, String password) throws Exception {
        return api.send("POST", "/api/v1/auth/login", "{\"email\":\"" + email + "\",\"password\":\"" + password + "\"}",
                null, from(address));
    }



    private Account register(String name) throws Exception {
        String email = name + "-" + UUID.randomUUID() + "@example.com";
        Reply reply = api.send("POST", "/api/v1/auth/register", "{\"email\":\"" + email + "\",\"password\":\""
                + PASSWORD + "\",\"displayName\":\"" + name + "\"}", null, from("192.0.2." + (int) (Math.random() * 250)));
        assertThat(reply.status()).isEqualTo(201);
        return api.account(email, PASSWORD, reply.body());
    }

    /** Status, body without the timestamp, and the headers a client could compare. */
    private static String fingerprint(Reply reply) {
        return reply.status() + " " + reply.rawWithoutTimestamp() + " " + reply.header("Retry-After") + " "
                + reply.header("WWW-Authenticate") + " " + reply.header("Content-Type");
    }

    @Test
    void fiveFailuresLockTheEmailEvenForTheRightPasswordAndTheLockExpires() throws Exception {
        Account ann = register("ann");
        for (int i = 0; i < 5; i++) {
            assertThat(login(ann.email(), "wrong-pass-" + i).code()).isEqualTo("INVALID_CREDENTIALS");
        }

        Reply locked = login(ann.email(), PASSWORD);
        assertThat(locked.status()).isEqualTo(429);
        assertThat(locked.code()).isEqualTo("RATE_LIMITED");
        assertThat(locked.body().get("message").asText()).isEqualTo("Too many attempts. Try again later.");
        long retryAfter = Long.parseLong(locked.header("Retry-After"));
        assertThat(retryAfter).isBetween(899L, 900L);
        assertThat(locked.body().get("retryAfterSeconds").asLong()).isEqualTo(retryAfter);
        // Upper case and spaces normalise to the same key.
        assertThat(login("  " + ann.email().toUpperCase() + " ", PASSWORD).status()).isEqualTo(429);

        CLOCK.advance(Duration.ofMinutes(15).plusSeconds(1));
        Reply after = login(ann.email(), PASSWORD);
        assertThat(after.status()).isEqualTo(200);
    }

    @Test
    void aSuccessClearsTheFailuresOfThatAccount() throws Exception {
        Account ann = register("clear");
        for (int i = 0; i < 4; i++) {
            login(ann.email(), "wrong-pass-" + i);
        }
        assertThat(login(ann.email(), PASSWORD).status()).isEqualTo(200);
        for (int i = 0; i < 4; i++) {
            assertThat(login(ann.email(), "wrong-again-" + i).status()).isEqualTo(401);
        }
        assertThat(login(ann.email(), PASSWORD).status()).isEqualTo(200);
    }

    @Test
    void knownAndUnknownEmailsLookTheSameBeforeAndAfterTheLock() throws Exception {
        Account ann = register("enum");
        String unknown = "nobody-" + UUID.randomUUID() + "@example.com";

        assertThat(fingerprint(login(unknown, "wrong-pass-0"))).isEqualTo(fingerprint(login(ann.email(),
                "wrong-pass-0")));
        for (int i = 1; i < 5; i++) {
            login(unknown, "wrong-pass-" + i);
            login(ann.email(), "wrong-pass-" + i);
        }
        Reply lockedUnknown = login(unknown, PASSWORD);
        Reply lockedKnown = login(ann.email(), PASSWORD);
        assertThat(lockedKnown.status()).isEqualTo(429);
        assertThat(fingerprint(lockedUnknown)).isEqualTo(fingerprint(lockedKnown));
    }

    @Test
    void anIpGetsTwentyLoginOrRegisterAttemptsAndAForgedForwardedForChangesNothing() throws Exception {
        Account ann = register("ip");
        for (int i = 0; i < 20; i++) {
            Reply reply = api.send("POST", "/api/v1/auth/login", "{\"email\":\"spray-" + i + "@example.com\","
                    + "\"password\":\"x\"}", null, Map.of("X-Real-IP", ip, "X-Forwarded-For", "10.9.9." + i));
            assertThat(reply.status()).isEqualTo(401);
        }
        // Login with the right password and register are both refused for this address.
        Reply refused = api.send("POST", "/api/v1/auth/login", "{\"email\":\"" + ann.email() + "\",\"password\":\""
                + PASSWORD + "\"}", null, Map.of("X-Real-IP", ip, "X-Forwarded-For", "10.8.8.8"));
        assertThat(refused.code()).isEqualTo("RATE_LIMITED");
        assertThat(api.send("POST", "/api/v1/auth/register", "{\"email\":\"new-" + UUID.randomUUID()
                + "@example.com\",\"password\":\"" + PASSWORD + "\",\"displayName\":\"Neo\"}", null, from(ip)).code())
                .isEqualTo("RATE_LIMITED");
        // Another address is not affected, and nobody's account got locked by the spray of one address.
        assertThat(api.send("POST", "/api/v1/auth/login", "{\"email\":\"" + ann.email() + "\",\"password\":\""
                + PASSWORD + "\"}", null, from("198.18.0.1")).status()).isEqualTo(200);

        // Refresh and logout are not throttled.
        Reply refreshed = api.send("POST", "/api/v1/auth/refresh", "{\"refreshToken\":\"" + ann.refreshToken()
                + "\"}", null, from(ip));
        assertThat(refreshed.status()).isEqualTo(200);
        assertThat(api.send("POST", "/api/v1/auth/logout", "{\"refreshToken\":\""
                + refreshed.body().get("refreshToken").asText() + "\"}", null, from(ip)).status()).isEqualTo(204);
    }

    @Test
    void accountDeletionPasswordsShareTheAccountLock() throws Exception {
        Account ann = register("del");
        for (int i = 0; i < 5; i++) {
            Reply wrong = api.send("DELETE", "/api/v1/me", "{\"password\":\"wrong-pass-" + i + "\"}",
                    ann.accessToken(), from(ip));
            assertThat(wrong.status()).isEqualTo(403);
            assertThat(wrong.code()).isEqualTo("PASSWORD_INCORRECT");
            assertThat(wrong.header("WWW-Authenticate")).isNull();
        }
        Reply locked = api.send("DELETE", "/api/v1/me", "{\"password\":\"" + PASSWORD + "\"}", ann.accessToken(),
                from(ip));
        assertThat(locked.code()).isEqualTo("RATE_LIMITED");
        assertThat(login(ann.email(), PASSWORD).code()).isEqualTo("RATE_LIMITED");
        // Nothing was deleted.
        assertThat(api.send("GET", "/api/v1/me", null, ann.accessToken()).status()).isEqualTo(200);
    }

    /**
     * Security review fix: the attempt is reserved atomically before the password check, so 10 wrong passwords sent at
     * once from one address reach the password check exactly 5 times, and that (email, address) pair ends locked.
     */
    @Test
    void tenParallelWrongPasswordsFromOneAddressGetExactlyFivePasswordChecksThenTheLock() throws Exception {
        Account ann = register("parallel");
        clearInvocations(passwordEncoder);
        int[] outcome = parallelWrongLogins(ann.email(), 10, i -> ip);
        assertThat(outcome).containsExactly(5, 5);
        verify(passwordEncoder, times(5)).matches(any(), any());

        Reply locked = login(ann.email(), PASSWORD);
        assertThat(locked.status()).isEqualTo(429);
        assertThat(Long.parseLong(locked.header("Retry-After"))).isBetween(890L, 900L);
        verify(passwordEncoder, times(5)).matches(any(), any());
    }

    /**
     * Stage 9 round 2 (security LOW 1), over real HTTP: proxy header values that are not IP literals are not sources of
     * their own. They all count against the socket peer, so rotating garbage values cannot dodge the per-source lock.
     */
    @Test
    void headerValuesThatAreNotIpLiteralsCountAgainstThePeer() throws Exception {
        Account ann = register("garbage");
        String[] garbage = {"unknown", "203.0.113.9:4444", "[2001:db8::5]", "not-an-ip", "fe80::1%eth0"};
        for (int i = 0; i < 5; i++) {
            assertThat(loginFrom(garbage[i], ann.email(), "wrong-pass-" + i).code()).isEqualTo("INVALID_CREDENTIALS");
        }
        // One source (the peer): locked now, whatever the header says.
        assertThat(loginFrom("203.0.113.10:5555", ann.email(), PASSWORD).code()).isEqualTo("RATE_LIMITED");
        // A real address from the trusted proxy is another source and still logs in.
        assertThat(loginFrom("198.18.41.1", ann.email(), PASSWORD).status()).isEqualTo(200);
    }

    /**
     * Stage 9 security review (targeted lockout DoS): an attacker who knows an email locks only their own source. The
     * owner, from an address with no recent failures, still logs in with the right password.
     */
    @Test
    void aLockedSourceDoesNotLockTheOwnerOutFromAnotherSource() throws Exception {
        Account ann = register("dos");
        String attacker = "203.0.113.77";
        String owner = "198.18.40.1";
        for (int i = 0; i < 5; i++) {
            assertThat(loginFrom(attacker, ann.email(), "wrong-pass-" + i).code()).isEqualTo("INVALID_CREDENTIALS");
        }
        assertThat(loginFrom(attacker, ann.email(), PASSWORD).code()).isEqualTo("RATE_LIMITED");

        assertThat(loginFrom(owner, ann.email(), PASSWORD).status()).isEqualTo(200);
        // The owner's success does not unlock the attacker's pair.
        Reply stillLocked = loginFrom(attacker, ann.email(), PASSWORD);
        assertThat(stillLocked.status()).isEqualTo(429);
        assertThat(Long.parseLong(stillLocked.header("Retry-After"))).isBetween(890L, 900L);
        // An IPv6 client counts per /64: another address of the same /64 is the same source.
        String v6 = "2001:db8:77:1::";
        for (int i = 0; i < 5; i++) {
            loginFrom(v6 + Integer.toHexString(i + 1), ann.email(), "wrong-pass-" + i);
        }
        assertThat(loginFrom(v6 + "ff", ann.email(), PASSWORD).code()).isEqualTo("RATE_LIMITED");
        assertThat(loginFrom("2001:db8:77:2::1", ann.email(), PASSWORD).status()).isEqualTo(200);
    }

    /**
     * Distributed guessing: one failure from each of 4 networks (IPv4 /24) reaches the per-email ceiling, which refuses
     * every new source, even with the right password, identically for known and unknown emails. The owner's
     * known-good source (an earlier successful login) still gets in, until it fails itself.
     */
    @Test
    void theCeilingRefusesNewSourcesButTheOwnersKnownSourceStillLogsIn() throws Exception {
        Account ann = register("spread");
        String unknown = "nobody-" + UUID.randomUUID() + "@example.com";
        String usual = "100.64.7.7";
        assertThat(loginFrom(usual, ann.email(), PASSWORD).status()).isEqualTo(200);
        for (int net = 0; net < 4; net++) {
            String address = "198.18." + (50 + net) + ".1";
            assertThat(loginFrom(address, ann.email(), "wrong-pass-" + net).status()).isEqualTo(401);
            assertThat(loginFrom(address, unknown, "wrong-pass-" + net).status()).isEqualTo(401);
        }
        Reply lockedKnown = loginFrom("198.18.60.1", ann.email(), PASSWORD);
        Reply lockedUnknown = loginFrom("198.18.60.1", unknown, PASSWORD);
        assertThat(lockedKnown.status()).isEqualTo(429);
        assertThat(lockedKnown.code()).isEqualTo("RATE_LIMITED");
        assertThat(Long.parseLong(lockedKnown.header("Retry-After"))).isBetween(890L, 900L);
        assertThat(fingerprint(lockedUnknown)).isEqualTo(fingerprint(lockedKnown));
        // A network that already failed is refused too.
        assertThat(loginFrom("198.18.50.2", ann.email(), PASSWORD).status()).isEqualTo(429);

        // The owner's usual source logs in; after a failure of its own it no longer passes the lock.
        assertThat(loginFrom(usual, ann.email(), PASSWORD).status()).isEqualTo(200);
        assertThat(loginFrom(usual, ann.email(), "wrong-pass-x").status()).isEqualTo(401);
        assertThat(loginFrom(usual, ann.email(), PASSWORD).status()).isEqualTo(429);

        CLOCK.advance(Duration.ofMinutes(15).plusSeconds(1));
        assertThat(loginFrom("198.18.61.1", ann.email(), PASSWORD).status()).isEqualTo(200);
    }

    /**
     * 009 carry-forward pin: a network that fails, then logs in, then fails again counts ONCE toward the
     * distinct-network ceiling (4), so a fourth network still gets its password checked.
     */
    @Test
    void aNetworkThatFailsSucceedsAndFailsAgainCountsOnceTowardTheCeiling() throws Exception {
        Account ann = register("recount");
        assertThat(loginFrom("198.20.1.1", ann.email(), "wrong-pass-a").status()).isEqualTo(401);
        assertThat(loginFrom("198.20.1.2", ann.email(), PASSWORD).status()).isEqualTo(200);
        assertThat(loginFrom("198.20.1.3", ann.email(), "wrong-pass-b").status()).isEqualTo(401);
        assertThat(loginFrom("198.20.2.1", ann.email(), "wrong-pass-c").status()).isEqualTo(401);
        assertThat(loginFrom("198.20.3.1", ann.email(), "wrong-pass-d").status()).isEqualTo(401);

        // Three distinct networks so far: the fourth is checked (and, with a wrong password, reaches the ceiling).
        assertThat(loginFrom("198.20.4.1", ann.email(), "wrong-pass-e").status()).isEqualTo(401);
        assertThat(loginFrom("198.20.5.1", ann.email(), PASSWORD).status()).isEqualTo(429);
    }

    /**
     * 009 carry-forward pin of the strict "clean source" rule: a known-good source passes the per-email lock only with
     * no failure of its own in the window; one wrong password from it (even before the lock) removes the bypass.
     */
    @Test
    void aKnownSourceWithAnEarlierFailureOfItsOwnDoesNotPassTheLock() throws Exception {
        Account ann = register("strict");
        String usual = "100.64.9.9";
        assertThat(loginFrom(usual, ann.email(), PASSWORD).status()).isEqualTo(200);
        assertThat(loginFrom(usual, ann.email(), "wrong-pass-own").status()).isEqualTo(401);
        // Its own network is the first of the four that lock the email for new sources.
        for (int net = 120; net < 123; net++) {
            assertThat(loginFrom("198.19." + net + ".9", ann.email(), "wrong-pass-" + net).status()).isEqualTo(401);
        }
        assertThat(loginFrom("198.19.130.9", ann.email(), PASSWORD).status()).isEqualTo(429);

        assertThat(loginFrom(usual, ann.email(), PASSWORD).status()).isEqualTo(429);
        CLOCK.advance(Duration.ofMinutes(15).plusSeconds(1));
        assertThat(loginFrom(usual, ann.email(), PASSWORD).status()).isEqualTo(200);
    }

    /**
     * The total cap: 20 failures spread over 20 IPv6 /64s of 3 /48s stay under the per-source, per-network (10) and
     * distinct-network (4) limits, but every attempt counts on the per-email total (20), which then locks the email for
     * every new source. The owner's known-good source still logs in.
     */
    @Test
    void theTotalCapLocksTheEmailWhenAttemptsAreSpreadOverManySlash64s() throws Exception {
        Account ann = register("rotate");
        String usual = "100.64.9.9";
        assertThat(loginFrom(usual, ann.email(), PASSWORD).status()).isEqualTo(200);
        for (int i = 0; i < 20; i++) {
            String address = "2001:db8:" + Integer.toHexString(0x90 + i % 3) + ":" + Integer.toHexString(i + 1)
                    + "::1";
            assertThat(loginFrom(address, ann.email(), "wrong-pass-" + i).status()).isEqualTo(401);
        }
        Reply locked = loginFrom("2001:db8:a0:1::1", ann.email(), PASSWORD);
        assertThat(locked.code()).isEqualTo("RATE_LIMITED");
        assertThat(Long.parseLong(locked.header("Retry-After"))).isBetween(890L, 900L);
        assertThat(loginFrom("2001:db8:90:ff::1", ann.email(), PASSWORD).code()).isEqualTo("RATE_LIMITED");
        assertThat(loginFrom(usual, ann.email(), PASSWORD).status()).isEqualTo(200);
    }

    /** One network alone never reaches the ceiling: its own limit (10) locks only that network for the email. */
    @Test
    void oneNetworkIsLimitedOnItsOwnAndNeverLocksOtherNetworks() throws Exception {
        Account ann = register("net");
        for (int i = 1; i <= 10; i++) {
            assertThat(loginFrom("203.0.113." + i, ann.email(), "wrong-pass-" + i).status()).isEqualTo(401);
        }
        Reply locked = loginFrom("203.0.113.11", ann.email(), PASSWORD);
        assertThat(locked.code()).isEqualTo("RATE_LIMITED");
        assertThat(Long.parseLong(locked.header("Retry-After"))).isBetween(890L, 900L);
        assertThat(loginFrom("198.18.70.1", ann.email(), PASSWORD).status()).isEqualTo(200);
    }

    /** 40 wrong passwords at once from 40 addresses of one /24 reach the password check exactly 10 times. */
    @Test
    void fortyParallelWrongPasswordsFromOneNetworkStopAtTheNetworkLimit() throws Exception {
        Account ann = register("swarm");
        clearInvocations(passwordEncoder);
        int[] outcome = parallelWrongLogins(ann.email(), 40, i -> "203.0.113." + (100 + i));
        assertThat(outcome).containsExactly(10, 30);
        verify(passwordEncoder, times(10)).matches(any(), any());
        assertThat(loginFrom("198.18.71.1", ann.email(), PASSWORD).status()).isEqualTo(200);
    }

    /** 20 wrong passwords at once from 20 networks: exactly 4 networks are counted, so 4 password checks. */
    @Test
    void twentyParallelWrongPasswordsFromTwentyNetworksStopAtTheCeiling() throws Exception {
        Account ann = register("botnet");
        clearInvocations(passwordEncoder);
        int[] outcome = parallelWrongLogins(ann.email(), 20, i -> "10." + (i + 1) + ".0.1");
        assertThat(outcome).containsExactly(4, 16);
        verify(passwordEncoder, times(4)).matches(any(), any());
        assertThat(loginFrom("198.18.72.1", ann.email(), PASSWORD).status()).isEqualTo(429);
    }

    /** The known-good list keeps the newest 5 sources per account, expires after 30 days, and goes with the account. */
    @Test
    void knownSourcesAreCappedAtFiveExpireAfterThirtyDaysAndAreDeletedWithTheAccount() throws Exception {
        Account ann = register("known");
        for (int i = 1; i <= 6; i++) {
            assertThat(loginFrom("100.65." + i + ".1", ann.email(), PASSWORD).status()).isEqualTo(200);
            CLOCK.advance(Duration.ofSeconds(1));
        }
        assertThat(knownSources(ann.email())).isEqualTo(5);
        lockForNewSources(ann.email(), 0);
        assertThat(loginFrom("100.65.1.1", ann.email(), PASSWORD).status()).isEqualTo(429); // dropped (oldest)
        assertThat(loginFrom("100.65.6.1", ann.email(), PASSWORD).status()).isEqualTo(200); // still known

        CLOCK.advance(Duration.ofDays(31));
        throttle.deleteExpired();
        assertThat(knownSources(ann.email())).isZero();
        lockForNewSources(ann.email(), 4);
        assertThat(loginFrom("100.65.6.1", ann.email(), PASSWORD).status()).isEqualTo(429);

        CLOCK.advance(Duration.ofMinutes(16));
        assertThat(loginFrom("100.65.6.1", ann.email(), PASSWORD).status()).isEqualTo(200);
        assertThat(knownSources(ann.email())).isEqualTo(1);
        Reply login = loginFrom("100.65.6.1", ann.email(), PASSWORD);
        assertThat(api.send("DELETE", "/api/v1/me", "{\"password\":\"" + PASSWORD + "\"}",
                login.body().get("accessToken").asText(), from("100.65.6.1")).status()).isEqualTo(204);
        assertThat(knownSources(ann.email())).isZero();
    }

    private void lockForNewSources(String email, int first) throws Exception {
        for (int net = first; net < first + 4; net++) {
            assertThat(loginFrom("198.19." + net + ".9", email, "wrong-pass-" + net).status()).isEqualTo(401);
        }
    }

    private int knownSources(String email) {
        return jdbc.queryForObject("SELECT count(*) FROM login_known_sources WHERE email_hash = ?", Integer.class,
                (Object) throttle.hash(email.toLowerCase()));
    }

    /** @return {401 count, 429 count} */
    private int[] parallelWrongLogins(String email, int n, java.util.function.IntFunction<String> addressOf)
            throws Exception {
        ExecutorService pool = Executors.newFixedThreadPool(n);
        CountDownLatch go = new CountDownLatch(1);
        try {
            List<Future<Reply>> replies = new ArrayList<>();
            for (int i = 0; i < n; i++) {
                String address = addressOf.apply(i);
                String guess = "wrong-pass-" + i;
                replies.add(pool.submit(() -> {
                    go.await();
                    return loginFrom(address, email, guess);
                }));
            }
            go.countDown();
            int unauthorized = 0;
            int throttled = 0;
            for (Future<Reply> reply : replies) {
                Reply r = reply.get(30, TimeUnit.SECONDS);
                assertThat(r.status()).isIn(401, 429);
                if (r.status() == 401) {
                    unauthorized++;
                } else {
                    throttled++;
                    assertThat(r.code()).isEqualTo("RATE_LIMITED");
                }
            }
            return new int[] {unauthorized, throttled};
        } finally {
            pool.shutdownNow();
        }
    }
}

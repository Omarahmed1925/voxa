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
        return api.send("POST", "/api/v1/auth/login", "{\"email\":\"" + email + "\",\"password\":\"" + password + "\"}",
                null, from(ip));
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
                    ann.accessToken());
            assertThat(wrong.status()).isEqualTo(403);
            assertThat(wrong.code()).isEqualTo("PASSWORD_INCORRECT");
            assertThat(wrong.header("WWW-Authenticate")).isNull();
        }
        Reply locked = api.send("DELETE", "/api/v1/me", "{\"password\":\"" + PASSWORD + "\"}", ann.accessToken());
        assertThat(locked.code()).isEqualTo("RATE_LIMITED");
        assertThat(login(ann.email(), PASSWORD).code()).isEqualTo("RATE_LIMITED");
        // Nothing was deleted.
        assertThat(api.send("GET", "/api/v1/me", null, ann.accessToken()).status()).isEqualTo(200);
    }

    /**
     * Security review fix: the attempt is reserved atomically before the password check, so 20 wrong passwords sent
     * at once reach the password check exactly 5 times (not 20), and the account ends locked.
     */
    @Test
    void twentyParallelWrongPasswordsGetExactlyFivePasswordChecksThenTheLock() throws Exception {
        Account ann = register("parallel");
        clearInvocations(passwordEncoder);
        ExecutorService pool = Executors.newFixedThreadPool(20);
        CountDownLatch go = new CountDownLatch(1);
        try {
            List<Future<Reply>> replies = new ArrayList<>();
            for (int i = 0; i < 20; i++) {
                String address = "203.0.113." + (i + 1);
                String guess = "wrong-pass-" + i;
                replies.add(pool.submit(() -> {
                    go.await();
                    return api.send("POST", "/api/v1/auth/login", "{\"email\":\"" + ann.email()
                            + "\",\"password\":\"" + guess + "\"}", null, from(address));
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
            assertThat(unauthorized).isEqualTo(5);
            assertThat(throttled).isEqualTo(15);
            verify(passwordEncoder, times(5)).matches(any(), any());
        } finally {
            pool.shutdownNow();
        }
        Reply locked = api.send("POST", "/api/v1/auth/login", "{\"email\":\"" + ann.email() + "\",\"password\":\""
                + PASSWORD + "\"}", null, from("203.0.113.200"));
        assertThat(locked.status()).isEqualTo(429);
        assertThat(Long.parseLong(locked.header("Retry-After"))).isBetween(890L, 900L);
        verify(passwordEncoder, times(5)).matches(any(), any());
    }
}

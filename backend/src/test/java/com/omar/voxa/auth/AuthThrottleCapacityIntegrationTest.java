package com.omar.voxa.auth;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.support.ApiTestClient;
import com.omar.voxa.support.ApiTestClient.Reply;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.TestPropertySource;

/**
 * Security review (spec 008 AC9-AC11), final design, over real HTTP and Postgres: the per-email lockout lives in the
 * database, so a flood of noise emails can neither unlock a locked account nor keep a fresh user out; the in-memory
 * per-address limit (10 windows here) buckets IPv4-mapped IPv6 with its IPv4 address, limits /64 rotation inside one
 * /48, and never answers 429 to a new address because of a flood.
 */
@TestPropertySource(properties = {
        "voxa.auth.rate-limit.max-keys=10",
        "voxa.auth.rate-limit.ip-max-attempts=20",
        "voxa.auth.rate-limit.ip48-max-attempts=50",
        "voxa.auth.trusted-proxy-header=X-Real-IP"})
class AuthThrottleCapacityIntegrationTest extends PostgresIntegrationTestBase {

    private static final String PASSWORD = "capacity-pass-8";

    @LocalServerPort
    private int port;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private LoginThrottle throttle;

    @Autowired
    private JdbcTemplate jdbc;

    private int nextAddress = 1;

    private String freshAddress() {
        String address = "198.18." + (nextAddress / 250) + "." + (nextAddress % 250 + 1);
        nextAddress++;
        return address;
    }

    private Reply login(ApiTestClient api, String email, String password, String address) throws Exception {
        return api.send("POST", "/api/v1/auth/login", "{\"email\":\"" + email + "\",\"password\":\"" + password
                + "\"}", null, Map.of("X-Real-IP", address));
    }

    private Reply login(ApiTestClient api, String email, String password) throws Exception {
        return login(api, email, password, freshAddress());
    }

    private String register(ApiTestClient api, String name) throws Exception {
        String email = name + "-" + UUID.randomUUID() + "@example.com";
        Reply reply = api.send("POST", "/api/v1/auth/register", "{\"email\":\"" + email + "\",\"password\":\""
                + PASSWORD + "\",\"displayName\":\"" + name + "\"}", null, Map.of("X-Real-IP", freshAddress()));
        assertThat(reply.status()).isEqualTo(201);
        return email;
    }

    @Test
    void floodingNoiseEmailsNeitherUnlocksAnAccountNorKeepsAFreshUserOut() throws Exception {
        ApiTestClient api = new ApiTestClient(port, objectMapper);
        String victim = register(api, "victim");
        String fresh = register(api, "fresh");
        String attacker = freshAddress();
        for (int i = 0; i < 5; i++) {
            assertThat(login(api, victim, "wrong-pass-" + i, attacker).status()).isEqualTo(401);
        }
        assertThat(login(api, victim, PASSWORD, attacker).status()).isEqualTo(429);

        for (int i = 0; i < 60; i++) {
            Reply reply = login(api, "noise-" + i + "-" + UUID.randomUUID() + "@example.com", "wrong-pass");
            assertThat(reply.status()).isEqualTo(401); // never a global 429
        }

        // Still locked, even with the right password: the lock is a database row, nothing to evict.
        Reply locked = login(api, victim, PASSWORD, attacker);
        assertThat(locked.status()).isEqualTo(429);
        assertThat(locked.code()).isEqualTo("RATE_LIMITED");
        assertThat(Long.parseLong(locked.header("Retry-After"))).isBetween(600L, 900L);
        // A fresh user still gets in.
        assertThat(login(api, fresh, PASSWORD).status()).isEqualTo(200);
        // Keys are hashes: no email is stored in the lockout table.
        assertThat(jdbc.queryForObject("SELECT count(*) FROM login_failures WHERE octet_length(email_hash) <> 32",
                Integer.class)).isZero();
        assertThat(jdbc.queryForObject("SELECT count(*) FROM login_failures WHERE locked_until IS NOT NULL",
                Integer.class)).isPositive();
    }

    @Test
    void theLockoutKeyIsAKeyedHashNotAPlainDigestOfTheEmail() throws Exception {
        ApiTestClient api = new ApiTestClient(port, objectMapper);
        String email = "keyed-" + UUID.randomUUID() + "@example.com";
        assertThat(login(api, email, "wrong-pass-1").status()).isEqualTo(401);

        byte[] plain = MessageDigest.getInstance("SHA-256").digest(email.getBytes(StandardCharsets.UTF_8));
        byte[] keyed = throttle.hash(email);
        assertThat(keyed).hasSize(32).isNotEqualTo(plain);
        // The row is stored under the keyed hash (security review LOW 4); nothing matches the plain digest.
        // Rows for the (email, source) and (email, network) pairs, the per-email total and the per-email networks
        // row (empty source hash); the source and the network are keyed hashes too.
        assertThat(jdbc.queryForList("SELECT failures FROM login_failures WHERE email_hash = ?", Integer.class,
                (Object) keyed)).containsExactly(1, 1, 1, 1);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM login_failures WHERE email_hash = ? "
                + "AND octet_length(source_hash) = 32", Integer.class, (Object) keyed)).isEqualTo(3);
        assertThat(jdbc.queryForObject("SELECT count(*) FROM login_failures WHERE email_hash = ?", Integer.class,
                (Object) plain)).isZero();
    }

    @Test
    void floodingAddressesNeverAnswers429ToANewAddress() throws Exception {
        ApiTestClient api = new ApiTestClient(port, objectMapper);
        String user = register(api, "addr");
        for (int i = 0; i < 40; i++) {
            assertThat(login(api, "nobody-" + i + "-" + UUID.randomUUID() + "@example.com", "wrong-pass")
                    .status()).isEqualTo(401);
        }
        assertThat(throttle.trackedIps()).isEqualTo(10);
        assertThat(login(api, user, PASSWORD).status()).isEqualTo(200);
    }

    @Test
    void ipv4MappedIpv6SharesTheIpv4BucketButDistinctClientsDoNot() throws Exception {
        ApiTestClient api = new ApiTestClient(port, objectMapper);
        for (int i = 0; i < 10; i++) {
            assertThat(login(api, "m-" + UUID.randomUUID() + "@example.com", "x", "203.0.113.9").status())
                    .isEqualTo(401);
            assertThat(login(api, "m-" + UUID.randomUUID() + "@example.com", "x", "::ffff:203.0.113.9").status())
                    .isEqualTo(401);
        }
        Reply limited = login(api, "m-" + UUID.randomUUID() + "@example.com", "x", "::ffff:cb00:7109");
        assertThat(limited.status()).isEqualTo(429);
        assertThat(limited.code()).isEqualTo("RATE_LIMITED");
        // The neighbour address is another client.
        assertThat(login(api, "m-" + UUID.randomUUID() + "@example.com", "x", "203.0.113.10").status())
                .isEqualTo(401);
    }

    @Test
    void rotatingSlash64sInsideOneSlash48IsLimited() throws Exception {
        ApiTestClient api = new ApiTestClient(port, objectMapper);
        int allowed = 0;
        for (int net = 1; net <= 10; net++) {
            for (int i = 1; i <= 10; i++) {
                Reply reply = login(api, "r-" + UUID.randomUUID() + "@example.com", "x",
                        "2001:db8:77:" + Integer.toHexString(net) + "::" + Integer.toHexString(i));
                if (reply.status() == 401) {
                    allowed++;
                } else {
                    assertThat(reply.status()).isEqualTo(429);
                }
            }
        }
        // Ten /64s of 10 attempts each stay under the /64 limit (20) but the /48 allows 50 in total.
        assertThat(allowed).isEqualTo(50);
        assertThat(login(api, "r-" + UUID.randomUUID() + "@example.com", "x", "2001:db8:78::1").status())
                .isEqualTo(401);
    }
}

package com.omar.voxa.security;

import static org.assertj.core.api.Assertions.assertThat;

import com.omar.voxa.support.TestSecrets;
import io.jsonwebtoken.Claims;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Base64;
import java.util.Date;
import java.util.UUID;
import javax.crypto.SecretKey;
import org.junit.jupiter.api.Test;
import org.springframework.mock.env.MockEnvironment;

class JwtServiceTest {

    /** A whole second, so iat/exp (seconds in the JWT) are exact. */
    private static final Instant NOW = Instant.parse("2026-12-05T21:30:00Z");
    private static final UUID USER_ID = UUID.fromString("0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11");
    private static final SecretKey KEY = Keys.hmacShaKeyFor(TestSecrets.JWT_SECRET.getBytes(StandardCharsets.UTF_8));
    private static final Base64.Encoder B64 = Base64.getUrlEncoder().withoutPadding();

    private final JwtService jwtService = serviceAt(NOW, TestSecrets.JWT_SECRET);

    private static JwtService serviceAt(Instant now, String secret) {
        JwtProperties properties = new JwtProperties(secret, Duration.ofMinutes(15), Duration.ofDays(30));
        return new JwtService(properties, Clock.fixed(now, ZoneOffset.UTC), new MockEnvironment());
    }

    private static Claims readClaims(String token) {
        return Jwts.parser().verifyWith(KEY).clock(() -> Date.from(NOW)).build().parseSignedClaims(token).getPayload();
    }

    @Test
    void issuedTokenHasSubjectTimesAndAccessTypeOnly() {
        Claims claims = readClaims(jwtService.issueAccessToken(USER_ID));

        assertThat(claims.getSubject()).isEqualTo(USER_ID.toString());
        assertThat(claims.getIssuedAt().toInstant()).isEqualTo(NOW);
        assertThat(claims.getExpiration().toInstant()).isEqualTo(NOW.plusSeconds(900));
        assertThat(claims.getExpiration().getTime() - claims.getIssuedAt().getTime()).isEqualTo(900_000L);
        assertThat(claims.get("type", String.class)).isEqualTo("access");
        // PII minimization: nothing but the standard claims and the type.
        assertThat(claims.keySet()).containsExactlyInAnyOrder("sub", "iat", "exp", "type");
    }

    @Test
    void issuedTokenIsHs256() {
        String header = jwtService.issueAccessToken(USER_ID).split("\\.")[0];
        assertThat(new String(Base64.getUrlDecoder().decode(header), StandardCharsets.UTF_8)).contains("\"HS256\"");
    }

    @Test
    void validTokenParsesToTheUserId() {
        assertThat(jwtService.parse(jwtService.issueAccessToken(USER_ID)))
                .isEqualTo(new AccessTokenResult.Valid(USER_ID));
    }

    @Test
    void tokenIsStillValidAtItsExpiryInstantAndExpiredOneSecondLater() {
        String token = jwtService.issueAccessToken(USER_ID);
        Instant exp = NOW.plusSeconds(900);

        assertThat(serviceAt(exp, TestSecrets.JWT_SECRET).parse(token)).isInstanceOf(AccessTokenResult.Valid.class);
        assertThat(serviceAt(exp.plusSeconds(1), TestSecrets.JWT_SECRET).parse(token))
                .isInstanceOf(AccessTokenResult.Expired.class);
    }

    @Test
    void tamperedPayloadIsInvalid() {
        String[] parts = jwtService.issueAccessToken(USER_ID).split("\\.");
        String otherPayload = B64.encodeToString(("{\"sub\":\"" + UUID.randomUUID()
                + "\",\"iat\":1796506200,\"exp\":1796507100,\"type\":\"access\"}").getBytes(StandardCharsets.UTF_8));

        assertThat(jwtService.parse(parts[0] + "." + otherPayload + "." + parts[2]))
                .isInstanceOf(AccessTokenResult.Invalid.class);
    }

    @Test
    void tokenSignedWithAnotherSecretIsInvalid() {
        String foreign = serviceAt(NOW, "another-test-only-secret-that-is-long-enough").issueAccessToken(USER_ID);

        assertThat(jwtService.parse(foreign)).isInstanceOf(AccessTokenResult.Invalid.class);
    }

    @Test
    void unsignedAlgNoneTokenIsInvalid() {
        String header = B64.encodeToString("{\"alg\":\"none\"}".getBytes(StandardCharsets.UTF_8));
        String payload = B64.encodeToString(("{\"sub\":\"" + USER_ID + "\",\"type\":\"access\",\"exp\":"
                + NOW.plusSeconds(900).getEpochSecond() + "}").getBytes(StandardCharsets.UTF_8));

        assertThat(jwtService.parse(header + "." + payload + ".")).isInstanceOf(AccessTokenResult.Invalid.class);
    }

    @Test
    void correctlySignedTokenOfAnotherTypeIsInvalid() {
        String refreshTyped = Jwts.builder()
                .subject(USER_ID.toString())
                .issuedAt(Date.from(NOW))
                .expiration(Date.from(NOW.plusSeconds(900)))
                .claim("type", "refresh")
                .signWith(KEY, Jwts.SIG.HS256)
                .compact();

        assertThat(jwtService.parse(refreshTyped)).isInstanceOf(AccessTokenResult.Invalid.class);
    }

    @Test
    void signedTokenWithoutTypeOrWithNonUuidSubjectIsInvalid() {
        String noType = Jwts.builder().subject(USER_ID.toString()).expiration(Date.from(NOW.plusSeconds(60)))
                .signWith(KEY, Jwts.SIG.HS256).compact();
        String badSubject = Jwts.builder().subject("42").claim("type", "access")
                .expiration(Date.from(NOW.plusSeconds(60))).signWith(KEY, Jwts.SIG.HS256).compact();
        String noSubject = Jwts.builder().claim("type", "access")
                .expiration(Date.from(NOW.plusSeconds(60))).signWith(KEY, Jwts.SIG.HS256).compact();

        assertThat(jwtService.parse(noType)).isInstanceOf(AccessTokenResult.Invalid.class);
        assertThat(jwtService.parse(badSubject)).isInstanceOf(AccessTokenResult.Invalid.class);
        assertThat(jwtService.parse(noSubject)).isInstanceOf(AccessTokenResult.Invalid.class);
    }

    @Test
    void garbageEmptyAndNullAreInvalid() {
        assertThat(jwtService.parse("not-a-jwt")).isInstanceOf(AccessTokenResult.Invalid.class);
        assertThat(jwtService.parse("a.b.c")).isInstanceOf(AccessTokenResult.Invalid.class);
        assertThat(jwtService.parse("")).isInstanceOf(AccessTokenResult.Invalid.class);
        assertThat(jwtService.parse(null)).isInstanceOf(AccessTokenResult.Invalid.class);
    }

    @Test
    void aLongSecretLikeOpensslRandBase64Of48StillSignsAndVerifiesHs256() {
        // 64 characters: Keys.hmacShaKeyFor labels such a key HmacSHA512; HS256 must still work with it.
        JwtService longSecret = serviceAt(NOW, "a".repeat(64));

        assertThat(longSecret.parse(longSecret.issueAccessToken(USER_ID))).isEqualTo(new AccessTokenResult.Valid(USER_ID));
    }

    @Test
    void hs384AndHs512TokensSignedWithTheSameSecretAreInvalid() {
        // A 64-byte secret (like `openssl rand -base64 48`) is strong enough for HS384/HS512 too, so
        // verifyWith(key) alone would accept them. Only HS256 is accepted, valid or expired.
        String secret = "b".repeat(64);
        JwtService service = serviceAt(NOW, secret);
        SecretKey longKey = Keys.hmacShaKeyFor(secret.getBytes(StandardCharsets.UTF_8));

        for (var algorithm : java.util.List.of(Jwts.SIG.HS384, Jwts.SIG.HS512)) {
            String valid = Jwts.builder().subject(USER_ID.toString()).claim("type", "access")
                    .issuedAt(Date.from(NOW)).expiration(Date.from(NOW.plusSeconds(900)))
                    .signWith(longKey, algorithm).compact();
            String expired = Jwts.builder().subject(USER_ID.toString()).claim("type", "access")
                    .issuedAt(Date.from(NOW.minusSeconds(1000))).expiration(Date.from(NOW.minusSeconds(100)))
                    .signWith(longKey, algorithm).compact();

            assertThat(service.parse(valid)).as(algorithm.getId()).isInstanceOf(AccessTokenResult.Invalid.class);
            assertThat(service.parse(expired)).as(algorithm.getId() + " expired")
                    .isInstanceOf(AccessTokenResult.Invalid.class);
        }
        assertThat(service.parse(service.issueAccessToken(USER_ID))).isEqualTo(new AccessTokenResult.Valid(USER_ID));
    }
}

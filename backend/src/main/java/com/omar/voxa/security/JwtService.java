package com.omar.voxa.security;

import io.jsonwebtoken.Claims;
import io.jsonwebtoken.ExpiredJwtException;
import io.jsonwebtoken.Header;
import io.jsonwebtoken.Jws;
import io.jsonwebtoken.JwtException;
import io.jsonwebtoken.JwtParser;
import io.jsonwebtoken.Jwts;
import io.jsonwebtoken.security.Keys;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Date;
import java.util.UUID;
import javax.crypto.SecretKey;
import org.springframework.core.env.Environment;

/**
 * Issues and verifies HS256 access tokens. Claims: {@code sub} (user id), {@code iat}, {@code exp},
 * {@code type = "access"}; no email or name. Tokens and parser messages are never logged.
 *
 * <p>Created in {@code SecurityConfig}, not component-scanned, so web slice tests get the same instance wiring.
 */
public class JwtService {

    static final String TYPE_CLAIM = "type";
    static final String ACCESS_TYPE = "access";
    /** The only accepted header {@code alg}. verifyWith(key) alone would also accept HS384/HS512 for a long key. */
    static final String ALGORITHM = Jwts.SIG.HS256.getId();

    private final SecretKey key;
    private final Duration accessTokenTtl;
    private final Clock clock;
    private final JwtParser parser;

    public JwtService(JwtProperties properties, Clock clock, Environment environment) {
        JwtSecretPolicy.enforce(properties.secret(), environment);
        this.key = Keys.hmacShaKeyFor(properties.secret().getBytes(StandardCharsets.UTF_8));
        this.accessTokenTtl = properties.accessTokenTtl();
        this.clock = clock;
        // Zero clock skew: the same server issues and verifies. Unsigned (alg: none) tokens are rejected.
        this.parser = Jwts.parser()
                .verifyWith(key)
                .clock(() -> Date.from(clock.instant()))
                .build();
    }

    public String issueAccessToken(UUID userId) {
        Instant now = clock.instant();
        return Jwts.builder()
                .subject(userId.toString())
                .issuedAt(Date.from(now))
                .expiration(Date.from(now.plus(accessTokenTtl)))
                .claim(TYPE_CLAIM, ACCESS_TYPE)
                .signWith(key, Jwts.SIG.HS256)
                .compact();
    }

    public AccessTokenResult parse(String token) {
        if (token == null || token.isBlank()) {
            return new AccessTokenResult.Invalid();
        }
        try {
            Jws<Claims> jws = parser.parseSignedClaims(token);
            if (!isHs256(jws.getHeader())) {
                return new AccessTokenResult.Invalid();
            }
            Claims claims = jws.getPayload();
            if (!ACCESS_TYPE.equals(claims.get(TYPE_CLAIM, String.class)) || claims.getSubject() == null) {
                return new AccessTokenResult.Invalid();
            }
            return new AccessTokenResult.Valid(UUID.fromString(claims.getSubject()));
        } catch (ExpiredJwtException e) {
            // Thrown after the signature check; still only an HS256 token counts as "expired" (refreshable).
            return isHs256(e.getHeader()) ? new AccessTokenResult.Expired() : new AccessTokenResult.Invalid();
        } catch (JwtException | IllegalArgumentException e) {
            // Malformed, bad signature, unsigned, wrong algorithm, missing or non-UUID subject.
            return new AccessTokenResult.Invalid();
        }
    }

    private static boolean isHs256(Header header) {
        return header != null && ALGORITHM.equals(header.getAlgorithm());
    }
}

package com.omar.voxa.auth;

import com.omar.voxa.common.error.TokenExpiredException;
import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.common.error.TokenKind;
import com.omar.voxa.security.JwtProperties;
import java.nio.charset.StandardCharsets;
import java.security.MessageDigest;
import java.security.NoSuchAlgorithmException;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.Base64;
import java.util.HexFormat;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Issues, rotates and revokes refresh tokens.
 *
 * <p>Every refresh revokes the presented token and issues a new one. Presenting a token that was already
 * revoked means it leaked or was replayed, so every token of that user is revoked (reuse detection).
 * There is no grace window: a client that loses a refresh response and retries with the old token ends all
 * of its sessions. The app's single-flight refresh keeps that rare.
 */
@Service
public class RefreshTokenService {

    private static final Logger log = LoggerFactory.getLogger(RefreshTokenService.class);
    private static final int TOKEN_BYTES = 32; // 256 bits -> 43 base64url characters without padding
    private static final Base64.Encoder BASE64_URL = Base64.getUrlEncoder().withoutPadding();

    private final RefreshTokenRepository repository;
    private final Clock clock;
    private final SecureRandom secureRandom;
    private final Duration ttl;

    public RefreshTokenService(
            RefreshTokenRepository repository, Clock clock, SecureRandom secureRandom, JwtProperties jwtProperties) {
        this.repository = repository;
        this.clock = clock;
        this.secureRandom = secureRandom;
        this.ttl = jwtProperties.refreshTokenTtl();
    }

    /** Creates a token for the user and returns the raw value. Only its hash is stored. */
    @Transactional
    public String issue(UUID userId) {
        byte[] bytes = new byte[TOKEN_BYTES];
        secureRandom.nextBytes(bytes);
        String rawToken = BASE64_URL.encodeToString(bytes);
        repository.save(new RefreshToken(userId, hash(rawToken), clock.instant().plus(ttl)));
        return rawToken;
    }

    /**
     * Revokes the presented token and issues a new one for the same user.
     *
     * <p>{@code noRollbackFor} is required: on reuse the revoke-all must commit even though the request fails.
     *
     * @throws TokenInvalidException unknown token, or reuse (after revoking all of the user's tokens)
     * @throws TokenExpiredException the token is past its expiry and was not revoked
     */
    @Transactional(noRollbackFor = TokenInvalidException.class)
    public RotatedRefreshToken rotate(String rawToken) {
        RefreshToken token = repository.findByTokenHash(hash(rawToken))
                .orElseThrow(() -> new TokenInvalidException(TokenKind.REFRESH));
        if (token.isRevoked()) {
            throw reuseDetected(token.getUserId());
        }
        if (!token.getExpiresAt().isAfter(clock.instant())) {
            throw new TokenExpiredException(TokenKind.REFRESH);
        }
        if (repository.revokeIfActive(token.getId()) == 0) {
            // A concurrent request rotated this token between our read and our update.
            throw reuseDetected(token.getUserId());
        }
        return new RotatedRefreshToken(token.getUserId(), issue(token.getUserId()));
    }

    /** Logout. Unknown, revoked and expired tokens are ignored, and reuse detection never runs here. */
    @Transactional
    public void revoke(String rawToken) {
        repository.revokeActiveByHash(hash(rawToken), clock.instant());
    }

    private TokenInvalidException reuseDetected(UUID userId) {
        int revoked = repository.revokeAllForUser(userId);
        // User id only: never the token or the email.
        log.warn("Refresh token reuse detected for user {}; revoked {} active token(s)", userId, revoked);
        return new TokenInvalidException(TokenKind.REFRESH);
    }

    /** Hex SHA-256. A fast hash is enough: the token has 256 bits of entropy and must be found by exact match. */
    static String hash(String rawToken) {
        try {
            byte[] digest = MessageDigest.getInstance("SHA-256").digest(rawToken.getBytes(StandardCharsets.UTF_8));
            return HexFormat.of().formatHex(digest);
        } catch (NoSuchAlgorithmException e) {
            throw new IllegalStateException("SHA-256 is required by every Java platform", e);
        }
    }
}

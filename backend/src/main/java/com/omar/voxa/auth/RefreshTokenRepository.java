package com.omar.voxa.auth;

import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

public interface RefreshTokenRepository extends JpaRepository<RefreshToken, Long> {

    Optional<RefreshToken> findByTokenHash(String tokenHash);

    /**
     * Atomic compare-and-set used by rotation: only one of two concurrent refreshes with the same token
     * can see 1 here; the other sees 0 and is handled as reuse.
     */
    @Modifying
    @Query("update RefreshToken t set t.revoked = true where t.id = :id and t.revoked = false")
    int revokeIfActive(@Param("id") Long id);

    /** Logout: revokes the token if it is still usable; unknown, revoked or expired tokens change nothing. */
    @Modifying
    @Query("update RefreshToken t set t.revoked = true "
            + "where t.tokenHash = :tokenHash and t.revoked = false and t.expiresAt > :now")
    int revokeActiveByHash(@Param("tokenHash") String tokenHash, @Param("now") Instant now);

    /** Reuse detection: ends every session of the user. Served by ix_refresh_tokens_user_id. */
    @Modifying
    @Query("update RefreshToken t set t.revoked = true where t.userId = :userId and t.revoked = false")
    int revokeAllForUser(@Param("userId") UUID userId);
}

package com.omar.voxa.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyLong;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoMoreInteractions;
import static org.mockito.Mockito.when;

import com.omar.voxa.common.error.TokenExpiredException;
import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.security.JwtProperties;
import java.security.SecureRandom;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Arrays;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.mockito.InOrder;
import org.springframework.test.util.ReflectionTestUtils;
import org.springframework.transaction.annotation.Transactional;

class RefreshTokenServiceTest {

    private static final Instant NOW = Instant.parse("2026-12-05T21:30:00Z");
    private static final UUID USER_ID = UUID.fromString("0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11");
    private static final String RAW = "raw-refresh-token-presented-by-the-client";

    private RefreshTokenRepository repository;
    private RefreshTokenService service;

    @BeforeEach
    void setUp() {
        repository = mock(RefreshTokenRepository.class);
        when(repository.save(any(RefreshToken.class))).thenAnswer(invocation -> invocation.getArgument(0));
        JwtProperties properties = new JwtProperties("unused-in-this-test", Duration.ofMinutes(15), Duration.ofDays(30));
        service = new RefreshTokenService(repository, Clock.fixed(NOW, ZoneOffset.UTC), new SecureRandom(), properties);
    }

    private static RefreshToken stored(long id, Instant expiresAt, boolean revoked) {
        RefreshToken token = new RefreshToken(USER_ID, RefreshTokenService.hash(RAW), expiresAt);
        ReflectionTestUtils.setField(token, "id", id);
        ReflectionTestUtils.setField(token, "revoked", revoked);
        return token;
    }

    @Test
    void issueReturnsA43CharBase64UrlTokenAndStoresOnlyItsSha256Hex() {
        String raw = service.issue(USER_ID);

        ArgumentCaptor<RefreshToken> saved = ArgumentCaptor.forClass(RefreshToken.class);
        verify(repository).save(saved.capture());
        assertThat(raw).matches("[A-Za-z0-9_-]{43}");
        assertThat(saved.getValue().getTokenHash())
                .matches("[0-9a-f]{64}")
                .isNotEqualTo(raw)
                .isEqualTo(RefreshTokenService.hash(raw));
        assertThat(saved.getValue().getUserId()).isEqualTo(USER_ID);
        assertThat(saved.getValue().getExpiresAt()).isEqualTo(NOW.plus(Duration.ofDays(30)));
        assertThat(saved.getValue().isRevoked()).isFalse();
    }

    @Test
    void issuedTokensAreUnique() {
        assertThat(service.issue(USER_ID)).isNotEqualTo(service.issue(USER_ID));
    }

    @Test
    void rotateRevokesThePresentedTokenAndReturnsANewOneForTheSameUser() {
        when(repository.findByTokenHash(RefreshTokenService.hash(RAW)))
                .thenReturn(Optional.of(stored(7L, NOW.plusSeconds(60), false)));
        when(repository.revokeIfActive(7L)).thenReturn(1);

        RotatedRefreshToken rotated = service.rotate(RAW);

        assertThat(rotated.userId()).isEqualTo(USER_ID);
        assertThat(rotated.refreshToken()).matches("[A-Za-z0-9_-]{43}").isNotEqualTo(RAW);
        InOrder order = inOrder(repository);
        order.verify(repository).revokeIfActive(7L);
        order.verify(repository).save(any(RefreshToken.class));
        verify(repository, never()).revokeAllForUser(any());
    }

    @Test
    void rotateWithUnknownTokenIsTokenInvalidWithoutRevokingAnything() {
        when(repository.findByTokenHash(anyString())).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.rotate(RAW)).isInstanceOf(TokenInvalidException.class);
        verify(repository, never()).revokeAllForUser(any());
        verify(repository, never()).revokeIfActive(anyLong());
        verify(repository, never()).save(any());
    }

    @Test
    void rotateWithExpiredUnrevokedTokenIsTokenExpired() {
        // expires_at <= now counts as expired.
        when(repository.findByTokenHash(anyString())).thenReturn(Optional.of(stored(7L, NOW, false)));

        assertThatThrownBy(() -> service.rotate(RAW)).isInstanceOf(TokenExpiredException.class);
        verify(repository, never()).revokeIfActive(anyLong());
        verify(repository, never()).revokeAllForUser(any());
        verify(repository, never()).save(any());
    }

    @Test
    void rotateWithRevokedTokenIsReuseAndRevokesEveryTokenOfTheUser() {
        when(repository.findByTokenHash(anyString())).thenReturn(Optional.of(stored(7L, NOW.plusSeconds(60), true)));

        assertThatThrownBy(() -> service.rotate(RAW)).isInstanceOf(TokenInvalidException.class);
        verify(repository).revokeAllForUser(USER_ID);
        verify(repository, never()).revokeIfActive(anyLong());
        verify(repository, never()).save(any());
    }

    @Test
    void rotateLosingTheRaceToAConcurrentRefreshIsHandledAsReuse() {
        when(repository.findByTokenHash(anyString())).thenReturn(Optional.of(stored(7L, NOW.plusSeconds(60), false)));
        when(repository.revokeIfActive(7L)).thenReturn(0);

        assertThatThrownBy(() -> service.rotate(RAW)).isInstanceOf(TokenInvalidException.class);
        verify(repository).revokeAllForUser(USER_ID);
        verify(repository, never()).save(any());
    }

    @Test
    void rotateCommitsTheReuseRevocationEvenThoughItThrows() throws NoSuchMethodException {
        Transactional transactional = RefreshTokenService.class.getMethod("rotate", String.class)
                .getAnnotation(Transactional.class);

        assertThat(Arrays.asList(transactional.noRollbackFor())).containsExactly(TokenInvalidException.class);
    }

    @Test
    void logoutRevokesOnlyThePresentedActiveTokenByHash() {
        when(repository.revokeActiveByHash(anyString(), any())).thenReturn(1);

        service.revoke(RAW);

        verify(repository).revokeActiveByHash(RefreshTokenService.hash(RAW), NOW);
        verifyNoMoreInteractions(repository);
    }

    @Test
    void logoutWithUnknownOrRevokedTokenNeverRunsReuseDetection() {
        when(repository.revokeActiveByHash(anyString(), any())).thenReturn(0);

        service.revoke("unknown-or-already-revoked");

        verify(repository).revokeActiveByHash(RefreshTokenService.hash("unknown-or-already-revoked"), NOW);
        verify(repository, never()).revokeAllForUser(any());
        verify(repository, never()).findByTokenHash(anyString());
    }
}

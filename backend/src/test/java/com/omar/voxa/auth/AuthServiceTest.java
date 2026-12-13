package com.omar.voxa.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.argThat;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.omar.voxa.auth.dto.AuthResponse;
import com.omar.voxa.auth.dto.LoginRequest;
import com.omar.voxa.auth.dto.RegisterRequest;
import com.omar.voxa.common.error.ApiException;
import com.omar.voxa.common.error.EmailTakenException;
import com.omar.voxa.common.error.InvalidCredentialsException;
import com.omar.voxa.security.JwtService;
import com.omar.voxa.user.User;
import com.omar.voxa.user.UserRepository;
import java.nio.charset.StandardCharsets;
import java.sql.SQLException;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.test.util.ReflectionTestUtils;

class AuthServiceTest {

    private static final Instant NOW = Instant.parse("2026-12-05T21:30:00.123456789Z");
    private static final UUID USER_ID = UUID.fromString("0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11");
    private static final String DUMMY_HASH = "$2a$12$dummy-hash-encoded-at-startup";
    private static final String USER_HASH = "$2a$12$hash-of-the-real-password";
    private static final String PASSWORD = "s3cretpass";

    private UserRepository userRepository;
    private RefreshTokenService refreshTokenService;
    private JwtService jwtService;
    private PasswordEncoder passwordEncoder;
    private AuthService authService;

    @BeforeEach
    void setUp() {
        userRepository = mock(UserRepository.class);
        refreshTokenService = mock(RefreshTokenService.class);
        jwtService = mock(JwtService.class);
        passwordEncoder = mock(PasswordEncoder.class);
        // First encode() is the dummy hash built in the constructor, the next one a user's password.
        when(passwordEncoder.encode(anyString())).thenReturn(DUMMY_HASH, USER_HASH);
        when(refreshTokenService.issue(any())).thenReturn("new-refresh-token");
        when(jwtService.issueAccessToken(any())).thenReturn("new-access-token");
        Clock clock = Clock.fixed(NOW, ZoneOffset.UTC);
        authService = new AuthService(userRepository, refreshTokenService, jwtService, passwordEncoder, clock,
                allowingThrottle());
    }

    private static User existingUser() {
        User user = new User("omar@example.com", USER_HASH, "Omar", Instant.parse("2026-12-01T10:00:00Z"));
        ReflectionTestUtils.setField(user, "id", USER_ID);
        return user;
    }

    @Test
    void registerStoresNormalizedEmailAndNameAndOnlyTheHashThenIssuesTokens() {
        when(userRepository.saveAndFlush(any(User.class))).thenAnswer(invocation -> {
            User user = invocation.getArgument(0);
            ReflectionTestUtils.setField(user, "id", USER_ID);
            return user;
        });

        AuthResponse response = authService.register(new RegisterRequest(" Omar@Example.COM ", PASSWORD, "  Omar "));

        ArgumentCaptor<User> saved = ArgumentCaptor.forClass(User.class);
        verify(userRepository).saveAndFlush(saved.capture());
        assertThat(saved.getValue().getEmail()).isEqualTo("omar@example.com");
        assertThat(saved.getValue().getDisplayName()).isEqualTo("Omar");
        assertThat(saved.getValue().getPasswordHash()).isEqualTo(USER_HASH).doesNotContain(PASSWORD);
        assertThat(saved.getValue().getCreatedAt()).isEqualTo(Instant.parse("2026-12-05T21:30:00.123456Z"));
        verify(passwordEncoder).encode(PASSWORD);
        verify(userRepository).existsByLowerEmail("omar@example.com");
        assertThat(response.accessToken()).isEqualTo("new-access-token");
        assertThat(response.refreshToken()).isEqualTo("new-refresh-token");
        assertThat(response.user().id()).isEqualTo(USER_ID);
        assertThat(response.user().email()).isEqualTo("omar@example.com");
        verify(refreshTokenService).issue(USER_ID);
        verify(jwtService).issueAccessToken(USER_ID);
    }

    @Test
    void registerWithExistingEmailIsEmailTakenWithoutHashingOrSaving() {
        when(userRepository.existsByLowerEmail("omar@example.com")).thenReturn(true);

        assertThatThrownBy(() -> authService.register(new RegisterRequest("OMAR@example.com", PASSWORD, "Omar")))
                .isInstanceOf(EmailTakenException.class);
        verify(passwordEncoder, never()).encode(PASSWORD);
        verify(userRepository, never()).saveAndFlush(any());
    }

    @Test
    void concurrentDuplicateHittingTheUniqueIndexIsEmailTaken() {
        var violation = new org.hibernate.exception.ConstraintViolationException(
                "duplicate key", new SQLException("duplicate key"), AuthService.EMAIL_UNIQUE_INDEX);
        when(userRepository.saveAndFlush(any())).thenThrow(new DataIntegrityViolationException("dup", violation));

        assertThatThrownBy(() -> authService.register(new RegisterRequest("omar@example.com", PASSWORD, "Omar")))
                .isInstanceOf(EmailTakenException.class);
        verify(refreshTokenService, never()).issue(any());
    }

    @Test
    void otherIntegrityViolationsAreNotDisguisedAsEmailTaken() {
        when(userRepository.saveAndFlush(any())).thenThrow(new DataIntegrityViolationException("ck_users_display_name_length"));

        assertThatThrownBy(() -> authService.register(new RegisterRequest("omar@example.com", PASSWORD, "Omar")))
                .isInstanceOf(DataIntegrityViolationException.class);
    }

    @Test
    void loginWithCorrectPasswordIssuesANewTokenPair() {
        when(userRepository.findByLowerEmail("omar@example.com")).thenReturn(Optional.of(existingUser()));
        when(passwordEncoder.matches(PASSWORD, USER_HASH)).thenReturn(true);

        AuthResponse response = authService.login(new LoginRequest(" Omar@Example.com", PASSWORD), "192.0.2.1");

        assertThat(response.accessToken()).isEqualTo("new-access-token");
        assertThat(response.refreshToken()).isEqualTo("new-refresh-token");
        assertThat(response.user().displayName()).isEqualTo("Omar");
        verify(refreshTokenService).issue(USER_ID);
    }

    @Test
    void loginWithUnknownEmailStillRunsBcryptAgainstTheDummyHash() {
        when(userRepository.findByLowerEmail(anyString())).thenReturn(Optional.empty());

        assertThatThrownBy(() -> authService.login(new LoginRequest("nobody@example.com", PASSWORD), "192.0.2.1"))
                .isInstanceOf(InvalidCredentialsException.class);
        verify(passwordEncoder).matches(PASSWORD, DUMMY_HASH);
        verify(refreshTokenService, never()).issue(any());
    }

    @Test
    void wrongPasswordAndUnknownEmailFailIdentically() {
        when(userRepository.findByLowerEmail("omar@example.com")).thenReturn(Optional.of(existingUser()));
        when(userRepository.findByLowerEmail("nobody@example.com")).thenReturn(Optional.empty());
        when(passwordEncoder.matches(anyString(), anyString())).thenReturn(false);

        Throwable wrongPassword = catchThrowable(() -> authService.login(
                new LoginRequest("omar@example.com", "wrong1234"), "192.0.2.1"));
        Throwable unknownEmail = catchThrowable(() -> authService.login(
                new LoginRequest("nobody@example.com", "wrong1234"), "192.0.2.1"));

        assertThat(wrongPassword).isExactlyInstanceOf(InvalidCredentialsException.class);
        assertThat(unknownEmail).isExactlyInstanceOf(InvalidCredentialsException.class);
        assertThat(((ApiException) wrongPassword).errorCode()).isEqualTo(((ApiException) unknownEmail).errorCode());
        assertThat(wrongPassword.getMessage()).isEqualTo(unknownEmail.getMessage());
        verify(refreshTokenService, never()).issue(any());
    }

    @Test
    void passwordOver72BytesIsInvalidCredentialsAndNeverReachesTheEncoder() {
        String tooLong = "a1" + "é".repeat(36); // 74 UTF-8 bytes
        assertThat(tooLong.getBytes(StandardCharsets.UTF_8)).hasSize(74);
        when(userRepository.findByLowerEmail("omar@example.com")).thenReturn(Optional.of(existingUser()));

        assertThatThrownBy(() -> authService.login(new LoginRequest("omar@example.com", tooLong), "192.0.2.1"))
                .isInstanceOf(InvalidCredentialsException.class);
        // One dummy comparison keeps the timing similar; the long input is never handed to BCrypt.
        verify(passwordEncoder, times(1)).matches(anyString(), eq(DUMMY_HASH));
        verify(passwordEncoder, never()).matches(eq(tooLong), anyString());
        verify(passwordEncoder, never()).matches(argThat(raw -> raw != null
                && raw.toString().getBytes(StandardCharsets.UTF_8).length > 72), anyString());
    }

    @Test
    void refreshRotatesAndReturnsTheNewPair() {
        when(refreshTokenService.rotate("old-refresh")).thenReturn(new RotatedRefreshToken(USER_ID, "rotated-refresh"));
        when(userRepository.findById(USER_ID)).thenReturn(Optional.of(existingUser()));

        AuthResponse response = authService.refresh("old-refresh");

        assertThat(response.refreshToken()).isEqualTo("rotated-refresh");
        assertThat(response.accessToken()).isEqualTo("new-access-token");
        assertThat(response.user().id()).isEqualTo(USER_ID);
    }

    @Test
    void logoutDelegatesToRevoke() {
        authService.logout("some-refresh");

        verify(refreshTokenService).revoke("some-refresh");
    }

    private static Throwable catchThrowable(Runnable action) {
        try {
            action.run();
            return null;
        } catch (RuntimeException e) {
            return e;
        }
    }

    /** The throttle itself is tested on the real path (AuthThrottleIntegrationTest); here it always allows. */
    private static LoginThrottle allowingThrottle() {
        LoginThrottle throttle = mock(LoginThrottle.class);
        when(throttle.begin(anyString(), anyString())).thenAnswer(invocation -> mock(LoginThrottle.Attempt.class));
        return throttle;
    }
}

package com.omar.voxa.auth;

import com.omar.voxa.auth.dto.AuthResponse;
import com.omar.voxa.auth.dto.LoginRequest;
import com.omar.voxa.auth.dto.RegisterRequest;
import com.omar.voxa.auth.validation.AuthRules;
import com.omar.voxa.common.error.EmailTakenException;
import com.omar.voxa.common.error.InvalidCredentialsException;
import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.common.error.TokenKind;
import com.omar.voxa.security.JwtService;
import com.omar.voxa.user.User;
import com.omar.voxa.user.UserRepository;
import com.omar.voxa.user.UserResponse;
import java.nio.charset.StandardCharsets;
import java.time.Clock;
import java.time.temporal.ChronoUnit;
import java.util.Optional;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;

/**
 * Registration, login, refresh and logout. Never logs emails, passwords or tokens.
 *
 * <p>Methods are deliberately not transactional as a whole: BCrypt takes about 0.25 s and must not hold a
 * database connection. Each repository call and {@link RefreshTokenService} method has its own transaction.
 */
@Service
public class AuthService {

    private static final Logger log = LoggerFactory.getLogger(AuthService.class);

    static final String EMAIL_UNIQUE_INDEX = "ux_users_email_lower";
    /** Compared against when the email is unknown, so that path costs one BCrypt check like a wrong password. */
    private static final String DUMMY_PASSWORD = "voxa-timing-equalizer-not-a-real-password-1";

    private final UserRepository userRepository;
    private final RefreshTokenService refreshTokenService;
    private final JwtService jwtService;
    private final PasswordEncoder passwordEncoder;
    private final Clock clock;
    private final LoginThrottle throttle;
    private final String dummyHash;

    public AuthService(UserRepository userRepository, RefreshTokenService refreshTokenService, JwtService jwtService,
                       PasswordEncoder passwordEncoder, Clock clock, LoginThrottle throttle) {
        this.userRepository = userRepository;
        this.refreshTokenService = refreshTokenService;
        this.jwtService = jwtService;
        this.passwordEncoder = passwordEncoder;
        this.clock = clock;
        this.throttle = throttle;
        // Encoded once with the real encoder, so the dummy check has the same work factor as real hashes.
        this.dummyHash = passwordEncoder.encode(DUMMY_PASSWORD);
    }

    /** @throws EmailTakenException the normalized email exists in any letter case */
    public AuthResponse register(RegisterRequest request) {
        if (userRepository.existsByLowerEmail(request.email())) {
            throw new EmailTakenException();
        }
        User user = new User(request.email(), passwordEncoder.encode(request.password()), request.displayName(),
                clock.instant().truncatedTo(ChronoUnit.MICROS));
        try {
            user = userRepository.saveAndFlush(user);
        } catch (DataIntegrityViolationException e) {
            // Two concurrent registrations for one email: the unique index decides.
            if (isEmailUniqueViolation(e)) {
                throw new EmailTakenException();
            }
            throw e;
        }
        return issueTokens(user);
    }

    /**
     * @throws InvalidCredentialsException unknown email or wrong password; identical in both cases
     * @throws com.omar.voxa.common.error.RateLimitedException the email is locked for this client source or for all
     *                                                         (checked before the password, keyed on the submitted
     *                                                         email whether or not it exists)
     */
    public AuthResponse login(LoginRequest request, String clientIp) {
        User user;
        // Reserved before the password is checked, so parallel guesses cannot outrun the lock.
        try (LoginThrottle.Attempt attempt = throttle.begin(request.email(), clientIp)) {
            String password = request.password();
            // BCrypt only reads 72 bytes (and Spring Security rejects more), so longer input can never match.
            boolean tooLong = password.getBytes(StandardCharsets.UTF_8).length > AuthRules.PASSWORD_MAX_UTF8_BYTES;
            Optional<User> found = userRepository.findByLowerEmail(request.email());
            if (found.isEmpty() || tooLong) {
                passwordEncoder.matches(tooLong ? DUMMY_PASSWORD : password, dummyHash);
                attempt.failed();
                throw failedLogin();
            }
            user = found.get();
            if (!passwordEncoder.matches(password, user.getPasswordHash())) {
                attempt.failed();
                throw failedLogin();
            }
            attempt.succeeded();
        }
        return issueTokens(user);
    }

    /**
     * @throws TokenInvalidException unknown or reused token (reuse revokes every token of the user)
     * @throws com.omar.voxa.common.error.TokenExpiredException expired token
     */
    public AuthResponse refresh(String refreshToken) {
        RotatedRefreshToken rotated = refreshTokenService.rotate(refreshToken);
        User user = userRepository.findById(rotated.userId())
                .orElseThrow(() -> new TokenInvalidException(TokenKind.REFRESH));
        return response(user, rotated.refreshToken());
    }

    /** Idempotent: unknown, revoked and expired tokens are ignored. */
    public void logout(String refreshToken) {
        refreshTokenService.revoke(refreshToken);
    }

    private AuthResponse issueTokens(User user) {
        return response(user, refreshTokenService.issue(user.getId()));
    }

    private AuthResponse response(User user, String refreshToken) {
        UUID userId = user.getId();
        return new AuthResponse(jwtService.issueAccessToken(userId), refreshToken, UserResponse.from(user));
    }

    private static InvalidCredentialsException failedLogin() {
        log.debug("Login failed");
        return new InvalidCredentialsException();
    }

    // Package-private for DuplicateEmailIntegrationTest.
    static boolean isEmailUniqueViolation(DataIntegrityViolationException e) {
        for (Throwable cause = e; cause != null; cause = cause.getCause()) {
            if (cause instanceof org.hibernate.exception.ConstraintViolationException violation
                    && EMAIL_UNIQUE_INDEX.equalsIgnoreCase(violation.getConstraintName())) {
                return true;
            }
            String message = cause.getMessage();
            if (message != null && message.contains(EMAIL_UNIQUE_INDEX)) {
                return true;
            }
        }
        return false;
    }
}

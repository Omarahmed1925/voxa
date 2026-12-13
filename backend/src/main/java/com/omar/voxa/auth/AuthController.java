package com.omar.voxa.auth;

import com.omar.voxa.auth.dto.AuthResponse;
import com.omar.voxa.auth.dto.LoginRequest;
import com.omar.voxa.auth.dto.LogoutRequest;
import com.omar.voxa.auth.dto.RefreshRequest;
import com.omar.voxa.auth.dto.RegisterRequest;
import com.omar.voxa.common.error.ErrorResponse;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/**
 * Public endpoints: none of them needs, or looks at, an access token. Login and register count against the client
 * IP's attempts ({@link LoginThrottle}); refresh and logout are not throttled.
 */
@RestController
@RequestMapping(path = "/api/v1/auth", produces = MediaType.APPLICATION_JSON_VALUE)
@Tag(name = "Auth", description = "Register, log in, refresh tokens, log out")
public class AuthController {

    private final AuthService authService;
    private final LoginThrottle throttle;
    private final ClientIpResolver clientIpResolver;

    public AuthController(AuthService authService, LoginThrottle throttle, ClientIpResolver clientIpResolver) {
        this.authService = authService;
        this.throttle = throttle;
        this.clientIpResolver = clientIpResolver;
    }

    @PostMapping(path = "/register", consumes = MediaType.APPLICATION_JSON_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    @Operation(summary = "Create an account", description = "Creates the user and returns a first token pair.")
    @ApiResponse(responseCode = "201", description = "Account created",
            content = @Content(schema = @Schema(implementation = AuthResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: invalid or missing field, or malformed JSON",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "409", description = "EMAIL_TAKEN: the email exists (in any letter case)",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "RATE_LIMITED: too many attempts from this address; wait "
            + "Retry-After seconds",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public AuthResponse register(@Valid @RequestBody RegisterRequest request, HttpServletRequest http) {
        throttle.attemptFromIp(clientIpResolver.resolve(http));
        return authService.register(request);
    }

    @PostMapping(path = "/login", consumes = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Log in", description = "Each login creates a new refresh token, so several devices can "
            + "be logged in at once.")
    @ApiResponse(responseCode = "200", description = "Logged in",
            content = @Content(schema = @Schema(implementation = AuthResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: blank or missing field, or malformed JSON",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "INVALID_CREDENTIALS: unknown email or wrong password "
            + "(the response does not say which)",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "RATE_LIMITED: too many failed attempts for this email from "
            + "this address, or from all addresses together (locked, even with the right password), or too many "
            + "attempts from this address; wait Retry-After seconds. The same for known and unknown emails",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public AuthResponse login(@Valid @RequestBody LoginRequest request, HttpServletRequest http) {
        String clientIp = clientIpResolver.resolve(http);
        throttle.attemptFromIp(clientIp);
        return authService.login(request, clientIp);
    }

    @PostMapping(path = "/refresh", consumes = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Rotate the token pair", description = "Revokes the presented refresh token and returns a "
            + "new pair. Presenting a token that was already used revokes every token of the user.")
    @ApiResponse(responseCode = "200", description = "New token pair",
            content = @Content(schema = @Schema(implementation = AuthResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: blank or missing refreshToken",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "TOKEN_EXPIRED: the refresh token expired. "
            + "TOKEN_INVALID: unknown, revoked or reused refresh token",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public AuthResponse refresh(@Valid @RequestBody RefreshRequest request) {
        return authService.refresh(request.refreshToken());
    }

    @PostMapping(path = "/logout", consumes = MediaType.APPLICATION_JSON_VALUE)
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Operation(summary = "Log out", description = "Revokes only the presented refresh token. Idempotent: unknown, "
            + "revoked or expired tokens also return 204. Needs no access token.")
    @ApiResponse(responseCode = "204", description = "Logged out (or nothing to do)")
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: blank or missing refreshToken",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public void logout(@Valid @RequestBody LogoutRequest request) {
        authService.logout(request.refreshToken());
    }
}

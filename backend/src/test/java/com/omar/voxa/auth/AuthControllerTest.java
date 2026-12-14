package com.omar.voxa.auth;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.omar.voxa.auth.dto.AuthResponse;
import com.omar.voxa.auth.dto.LoginRequest;
import com.omar.voxa.auth.dto.RegisterRequest;
import com.omar.voxa.common.error.EmailTakenException;
import com.omar.voxa.common.error.InvalidCredentialsException;
import com.omar.voxa.common.error.TokenExpiredException;
import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.common.error.TokenKind;
import com.omar.voxa.security.JwtProperties;
import com.omar.voxa.security.JwtService;
import com.omar.voxa.support.SecurityTestConfig;
import com.omar.voxa.support.TestSecrets;
import com.omar.voxa.user.UserResponse;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.mock.env.MockEnvironment;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

@WebMvcTest(controllers = AuthController.class, excludeAutoConfiguration = UserDetailsServiceAutoConfiguration.class)
@Import(SecurityTestConfig.class)
@TestPropertySource(properties = TestSecrets.JWT_SECRET_PROPERTY)
class AuthControllerTest {

    /** The AI consent gate's interceptor is part of the MVC slice; allowed by default (a void mock). */
    @MockitoBean
    private com.omar.voxa.user.AiConsentService aiConsentService;

    private static final String PASSWORD = "s3cretpass";
    private static final UUID USER_ID = UUID.fromString("0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11");
    private static final String TIMESTAMP = "2026-12-05T21:30:00.123Z";
    private static final String REALM_ONLY = "Bearer realm=\"voxa\"";
    private static final AuthResponse AUTH_RESPONSE = new AuthResponse("access.jwt.value", "refresh-token-43",
            new UserResponse(USER_ID, "omar@example.com", "Omar", Instant.parse("2026-12-06T10:00:00Z"), false));

    @Autowired
    private MockMvc mockMvc;

    @MockitoBean
    private AuthService authService;

    @MockitoBean
    private LoginThrottle throttle;

    @MockitoBean
    private ClientIpResolver clientIpResolver;

    private ResultActions postJson(String path, String json, String authorization) throws Exception {
        var request = post(path).contentType(MediaType.APPLICATION_JSON).content(json);
        if (authorization != null) {
            request.header(HttpHeaders.AUTHORIZATION, authorization);
        }
        return mockMvc.perform(request);
    }

    private ResultActions postJson(String path, String json) throws Exception {
        return postJson(path, json, null);
    }

    private static ResultActions expectValidationError(ResultActions actions, String message) throws Exception {
        return actions.andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.message").value(message))
                .andExpect(jsonPath("$.timestamp").value(TIMESTAMP))
                .andExpect(content().string(not(containsString(PASSWORD))));
    }

    // ---- register ----

    @Test
    void registerReturns201WithTokensAndUserAndPassesNormalizedInput() throws Exception {
        when(authService.register(any())).thenReturn(AUTH_RESPONSE);

        postJson("/api/v1/auth/register",
                "{\"email\":\" Omar@Example.com \",\"password\":\"" + PASSWORD + "\",\"displayName\":\" Omar \"}")
                .andExpect(status().isCreated())
                .andExpect(header().doesNotExist(HttpHeaders.LOCATION))
                .andExpect(jsonPath("$.accessToken").value("access.jwt.value"))
                .andExpect(jsonPath("$.refreshToken").value("refresh-token-43"))
                .andExpect(jsonPath("$.user.id").value(USER_ID.toString()))
                .andExpect(jsonPath("$.user.email").value("omar@example.com"))
                .andExpect(jsonPath("$.user.displayName").value("Omar"))
                .andExpect(jsonPath("$.user.createdAt").value("2026-12-06T10:00:00Z"))
                .andExpect(jsonPath("$.user.password").doesNotExist())
                .andExpect(jsonPath("$.user.passwordHash").doesNotExist())
                .andExpect(content().string(not(containsString(PASSWORD))));

        ArgumentCaptor<RegisterRequest> captor = ArgumentCaptor.forClass(RegisterRequest.class);
        verify(authService).register(captor.capture());
        org.assertj.core.api.Assertions.assertThat(captor.getValue().email()).isEqualTo("omar@example.com");
        org.assertj.core.api.Assertions.assertThat(captor.getValue().displayName()).isEqualTo("Omar");
        org.assertj.core.api.Assertions.assertThat(captor.getValue().password()).isEqualTo(PASSWORD);
    }

    @Test
    void registerWithInvalidEmailIs400WithLeafFieldName() throws Exception {
        expectValidationError(postJson("/api/v1/auth/register",
                "{\"email\":\"omar@example\",\"password\":\"" + PASSWORD + "\",\"displayName\":\"Omar\"}"),
                "email: must be a valid email address");
        verify(authService, never()).register(any());
    }

    @Test
    void registerWithWeakPasswordIs400AndNeverEchoesIt() throws Exception {
        expectValidationError(postJson("/api/v1/auth/register",
                "{\"email\":\"omar@example.com\",\"password\":\"abcdefgh\",\"displayName\":\"Omar\"}"),
                "password: must contain a digit")
                .andExpect(content().string(not(containsString("abcdefgh"))));
    }

    @Test
    void registerWithShortNameIs400() throws Exception {
        expectValidationError(postJson("/api/v1/auth/register",
                "{\"email\":\"omar@example.com\",\"password\":\"" + PASSWORD + "\",\"displayName\":\"  A  \"}"),
                "displayName: must be between 2 and 50 characters");
    }

    @Test
    void registerWithMissingFieldsIs400ListingEachFieldSorted() throws Exception {
        expectValidationError(postJson("/api/v1/auth/register", "{\"password\":\"" + PASSWORD + "\"}"),
                "displayName: must not be null; email: must not be blank");
    }

    @Test
    void registerWithMalformedJsonIs400() throws Exception {
        expectValidationError(postJson("/api/v1/auth/register", "{\"email\": \"omar@example.com\", \"password\": "),
                "The request is malformed or invalid.");
    }

    @Test
    void registerWithTakenEmailIs409() throws Exception {
        when(authService.register(any())).thenThrow(new EmailTakenException());

        postJson("/api/v1/auth/register",
                "{\"email\":\"OMAR@example.com\",\"password\":\"" + PASSWORD + "\",\"displayName\":\"Omar\"}")
                .andExpect(status().isConflict())
                .andExpect(jsonPath("$.code").value("EMAIL_TAKEN"))
                .andExpect(jsonPath("$.message").value("An account with this email already exists."))
                .andExpect(jsonPath("$.timestamp").value(TIMESTAMP));
    }

    // ---- login ----

    @Test
    void loginReturns200WithTokensAndUser() throws Exception {
        when(authService.login(any(), any())).thenReturn(AUTH_RESPONSE);

        postJson("/api/v1/auth/login", "{\"email\":\"Omar@Example.com\",\"password\":\"" + PASSWORD + "\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.accessToken").value("access.jwt.value"))
                .andExpect(jsonPath("$.refreshToken").value("refresh-token-43"))
                .andExpect(jsonPath("$.user.email").value("omar@example.com"));

        ArgumentCaptor<LoginRequest> captor = ArgumentCaptor.forClass(LoginRequest.class);
        verify(authService).login(captor.capture(), any());
        org.assertj.core.api.Assertions.assertThat(captor.getValue().email()).isEqualTo("omar@example.com");
    }

    @Test
    void loginWithBadCredentialsIs401WithChallengeAndNoHintWhichPartWasWrong() throws Exception {
        when(authService.login(any(), any())).thenThrow(new InvalidCredentialsException());

        postJson("/api/v1/auth/login", "{\"email\":\"omar@example.com\",\"password\":\"" + PASSWORD + "\"}")
                .andExpect(status().isUnauthorized())
                .andExpect(header().string(HttpHeaders.WWW_AUTHENTICATE, REALM_ONLY))
                .andExpect(jsonPath("$.code").value("INVALID_CREDENTIALS"))
                .andExpect(jsonPath("$.message").value("Email or password is incorrect."))
                .andExpect(content().string(not(containsString(PASSWORD))));
    }

    @Test
    void loginWithBlankFieldsIs400() throws Exception {
        expectValidationError(postJson("/api/v1/auth/login", "{\"email\":\"  \",\"password\":\"\"}"),
                "email: must not be blank; password: must not be blank");
    }

    // ---- refresh ----

    @Test
    void refreshReturns200WithTheRotatedPair() throws Exception {
        when(authService.refresh("old-refresh")).thenReturn(AUTH_RESPONSE);

        postJson("/api/v1/auth/refresh", "{\"refreshToken\":\"old-refresh\"}")
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.accessToken").value("access.jwt.value"))
                .andExpect(jsonPath("$.refreshToken").value("refresh-token-43"));
    }

    @Test
    void refreshWithExpiredTokenIs401TokenExpired() throws Exception {
        when(authService.refresh(anyString())).thenThrow(new TokenExpiredException(TokenKind.REFRESH));

        postJson("/api/v1/auth/refresh", "{\"refreshToken\":\"old-refresh\"}")
                .andExpect(status().isUnauthorized())
                .andExpect(header().string(HttpHeaders.WWW_AUTHENTICATE,
                        "Bearer realm=\"voxa\", error=\"invalid_token\", error_description=\"The refresh token expired\""))
                .andExpect(jsonPath("$.code").value("TOKEN_EXPIRED"))
                .andExpect(jsonPath("$.message").value("The token has expired."));
    }

    @Test
    void refreshWithUnknownOrReusedTokenIs401TokenInvalid() throws Exception {
        when(authService.refresh(anyString())).thenThrow(new TokenInvalidException(TokenKind.REFRESH));

        postJson("/api/v1/auth/refresh", "{\"refreshToken\":\"old-refresh\"}")
                .andExpect(status().isUnauthorized())
                .andExpect(header().string(HttpHeaders.WWW_AUTHENTICATE,
                        "Bearer realm=\"voxa\", error=\"invalid_token\", error_description=\"The refresh token is invalid\""))
                .andExpect(jsonPath("$.code").value("TOKEN_INVALID"))
                .andExpect(jsonPath("$.message").value("The token is invalid."));
    }

    @ParameterizedTest
    @ValueSource(strings = {"{}", "{\"refreshToken\":\"\"}", "{\"refreshToken\":\"   \"}"})
    void refreshWithBlankOrMissingTokenIs400(String body) throws Exception {
        expectValidationError(postJson("/api/v1/auth/refresh", body), "refreshToken: must not be blank");
        verify(authService, never()).refresh(anyString());
    }

    // ---- logout ----

    @Test
    void logoutReturns204WithEmptyBody() throws Exception {
        postJson("/api/v1/auth/logout", "{\"refreshToken\":\"some-refresh\"}")
                .andExpect(status().isNoContent())
                .andExpect(content().string(""));

        verify(authService).logout("some-refresh");
    }

    @Test
    void logoutIsIdempotentForUnknownTokens() throws Exception {
        // The service ignores unknown/revoked/expired tokens; the endpoint never turns that into an error.
        postJson("/api/v1/auth/logout", "{\"refreshToken\":\"unknown\"}").andExpect(status().isNoContent());
        postJson("/api/v1/auth/logout", "{\"refreshToken\":\"unknown\"}").andExpect(status().isNoContent());
    }

    @Test
    void logoutWithBlankTokenIs400() throws Exception {
        expectValidationError(postJson("/api/v1/auth/logout", "{\"refreshToken\":\"\"}"),
                "refreshToken: must not be blank");
        verify(authService, never()).logout(anyString());
    }

    // ---- public endpoints ignore the Authorization header ----

    @ParameterizedTest
    @ValueSource(strings = {"Bearer garbage", "Bearer ", "Basic dXNlcjpwYXNz"})
    void authEndpointsWorkWithAGarbageAuthorizationHeader(String authorization) throws Exception {
        when(authService.login(any(), any())).thenReturn(AUTH_RESPONSE);
        when(authService.refresh(anyString())).thenReturn(AUTH_RESPONSE);
        when(authService.register(any())).thenReturn(AUTH_RESPONSE);

        postJson("/api/v1/auth/login", "{\"email\":\"omar@example.com\",\"password\":\"" + PASSWORD + "\"}",
                authorization).andExpect(status().isOk());
        postJson("/api/v1/auth/register",
                "{\"email\":\"omar@example.com\",\"password\":\"" + PASSWORD + "\",\"displayName\":\"Omar\"}",
                authorization).andExpect(status().isCreated());
        postJson("/api/v1/auth/refresh", "{\"refreshToken\":\"old-refresh\"}", authorization)
                .andExpect(status().isOk());
        postJson("/api/v1/auth/logout", "{\"refreshToken\":\"old-refresh\"}", authorization)
                .andExpect(status().isNoContent());
    }

    @Test
    void logoutWorksWithAnExpiredAccessToken() throws Exception {
        // AC1i: logout needs no access token, so it still works after the access token expired.
        String expired = new JwtService(
                new JwtProperties(TestSecrets.JWT_SECRET, Duration.ofMinutes(15), Duration.ofDays(30)),
                Clock.fixed(TestSecrets.FIXED_NOW.minus(Duration.ofHours(1)), ZoneOffset.UTC), new MockEnvironment())
                .issueAccessToken(USER_ID);

        postJson("/api/v1/auth/logout", "{\"refreshToken\":\"r\"}", "Bearer " + expired)
                .andExpect(status().isNoContent());
        verify(authService).logout("r");
    }
}

package com.omar.voxa.user;

import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.omar.voxa.auth.ClientIpResolver;
import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.common.error.TokenKind;
import com.omar.voxa.security.JwtProperties;
import com.omar.voxa.security.JwtService;
import com.omar.voxa.support.SecurityTestConfig;
import com.omar.voxa.support.TestSecrets;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.http.HttpHeaders;
import org.springframework.mock.env.MockEnvironment;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.ResultActions;

@WebMvcTest(controllers = MeController.class, excludeAutoConfiguration = UserDetailsServiceAutoConfiguration.class)
@Import({SecurityTestConfig.class, ClientIpResolver.class})
@TestPropertySource(properties = TestSecrets.JWT_SECRET_PROPERTY)
class MeControllerTest {

    /** The AI consent gate's interceptor is part of the MVC slice; allowed by default (a void mock). */
    @MockitoBean
    private com.omar.voxa.user.AiConsentService aiConsentService;

    private static final UUID USER_ID = UUID.fromString("0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11");
    private static final String REALM_ONLY = "Bearer realm=\"voxa\"";
    private static final String EXPIRED_CHALLENGE =
            "Bearer realm=\"voxa\", error=\"invalid_token\", error_description=\"The access token expired\"";
    private static final String INVALID_CHALLENGE =
            "Bearer realm=\"voxa\", error=\"invalid_token\", error_description=\"The access token is invalid\"";

    @Autowired
    private MockMvc mockMvc;

    /** The real service from SecurityConfig, using the test secret and the fixed clock. */
    @Autowired
    private JwtService jwtService;

    @MockitoBean
    private UserService userService;

    @MockitoBean
    private AccountDeletionService accountDeletionService;

    private static JwtService jwtServiceAt(Instant now, String secret) {
        return new JwtService(new JwtProperties(secret, Duration.ofMinutes(15), Duration.ofDays(30)),
                Clock.fixed(now, ZoneOffset.UTC), new MockEnvironment());
    }

    private ResultActions getMe(String authorization) throws Exception {
        var request = get("/api/v1/me");
        if (authorization != null) {
            request.header(HttpHeaders.AUTHORIZATION, authorization);
        }
        return mockMvc.perform(request);
    }

    private static void expect401(ResultActions actions, String code, String message, String challenge)
            throws Exception {
        actions.andExpect(status().isUnauthorized())
                .andExpect(header().string(HttpHeaders.WWW_AUTHENTICATE, challenge))
                .andExpect(jsonPath("$.code").value(code))
                .andExpect(jsonPath("$.message").value(message))
                .andExpect(jsonPath("$.timestamp").value("2026-12-05T21:30:00.123Z"));
    }

    @Test
    void validAccessTokenReturnsTheCurrentUser() throws Exception {
        when(userService.getCurrentUser(USER_ID)).thenReturn(
                new UserResponse(USER_ID, "omar@example.com", "Omar", Instant.parse("2026-12-06T10:00:00Z"), false));

        getMe("Bearer " + jwtService.issueAccessToken(USER_ID))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.id").value(USER_ID.toString()))
                .andExpect(jsonPath("$.email").value("omar@example.com"))
                .andExpect(jsonPath("$.displayName").value("Omar"))
                .andExpect(jsonPath("$.createdAt").value("2026-12-06T10:00:00Z"))
                .andExpect(jsonPath("$.passwordHash").doesNotExist());
    }

    @Test
    void noAuthorizationHeaderIsUnauthorized() throws Exception {
        expect401(getMe(null), "UNAUTHORIZED", "Authentication is required.", REALM_ONLY);
        verifyNoInteractions(userService);
    }

    @Test
    void tokenMinted16MinutesAgoIsExpired() throws Exception {
        String expired = jwtServiceAt(TestSecrets.FIXED_NOW.minus(Duration.ofMinutes(16)), TestSecrets.JWT_SECRET)
                .issueAccessToken(USER_ID);

        expect401(getMe("Bearer " + expired), "TOKEN_EXPIRED", "The token has expired.", EXPIRED_CHALLENGE);
        verifyNoInteractions(userService);
    }

    @Test
    void tokenWithABadSignatureIsInvalid() throws Exception {
        String foreign = jwtServiceAt(TestSecrets.FIXED_NOW, "a-different-test-only-secret-of-enough-bytes")
                .issueAccessToken(USER_ID);

        expect401(getMe("Bearer " + foreign), "TOKEN_INVALID", "The token is invalid.", INVALID_CHALLENGE);
        verifyNoInteractions(userService);
    }

    @Test
    void nonBearerSchemeIsInvalid() throws Exception {
        expect401(getMe("Basic xyz"), "TOKEN_INVALID", "The token is invalid.", INVALID_CHALLENGE);
    }

    @Test
    void aRefreshTokenStringIsNotAnAccessToken() throws Exception {
        expect401(getMe("Bearer 9fQ1m2Zx0aBcDeFgHiJkLmNoPqRsTuVwXyZ012345-_"), "TOKEN_INVALID",
                "The token is invalid.", INVALID_CHALLENGE);
    }

    private ResultActions deleteMe(String json) throws Exception {
        return mockMvc.perform(org.springframework.test.web.servlet.request.MockMvcRequestBuilders.delete("/api/v1/me")
                .header(HttpHeaders.AUTHORIZATION, "Bearer " + jwtService.issueAccessToken(USER_ID))
                .contentType(org.springframework.http.MediaType.APPLICATION_JSON).content(json));
    }

    @Test
    void deleteAccountAnswers204WithNoBody() throws Exception {
        deleteMe("{\"password\":\"s3cretpass\"}")
                .andExpect(status().isNoContent())
                .andExpect(org.springframework.test.web.servlet.result.MockMvcResultMatchers.content().string(""));
        org.mockito.Mockito.verify(accountDeletionService).delete(eq(USER_ID), eq("s3cretpass"), anyString());
    }

    @Test
    void deleteAccountNeedsAPasswordAndMapsAWrongOneTo403() throws Exception {
        for (String bad : new String[] {"{}", "{\"password\":\"  \"}", "not json"}) {
            deleteMe(bad).andExpect(status().isBadRequest()).andExpect(jsonPath("$.code").value("VALIDATION_ERROR"));
        }
        verifyNoInteractions(accountDeletionService);

        org.mockito.Mockito.doThrow(new com.omar.voxa.common.error.PasswordIncorrectException())
                .when(accountDeletionService).delete(eq(USER_ID), eq("wrong-pass"), anyString());
        deleteMe("{\"password\":\"wrong-pass\"}")
                .andExpect(status().isForbidden())
                .andExpect(header().doesNotExist(HttpHeaders.WWW_AUTHENTICATE))
                .andExpect(jsonPath("$.code").value("PASSWORD_INCORRECT"))
                .andExpect(jsonPath("$.message").value("The password is incorrect."));

        org.mockito.Mockito.doThrow(new com.omar.voxa.common.error.RateLimitedException(Duration.ofSeconds(899)))
                .when(accountDeletionService).delete(eq(USER_ID), eq("locked-pass"), anyString());
        deleteMe("{\"password\":\"locked-pass\"}")
                .andExpect(status().isTooManyRequests())
                .andExpect(header().string(HttpHeaders.RETRY_AFTER, "899"))
                .andExpect(jsonPath("$.code").value("RATE_LIMITED"))
                .andExpect(jsonPath("$.retryAfterSeconds").value(899));
    }

    @Test
    void validTokenOfADeletedUserIsInvalid() throws Exception {
        when(userService.getCurrentUser(USER_ID)).thenThrow(new TokenInvalidException(TokenKind.ACCESS));

        expect401(getMe("Bearer " + jwtService.issueAccessToken(USER_ID)), "TOKEN_INVALID", "The token is invalid.",
                INVALID_CHALLENGE);
    }
}

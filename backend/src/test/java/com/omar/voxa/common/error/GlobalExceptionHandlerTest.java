package com.omar.voxa.common.error;

import static org.hamcrest.Matchers.containsString;
import static org.hamcrest.Matchers.not;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.header;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.omar.voxa.security.JwtService;
import com.omar.voxa.support.SecurityTestConfig;
import com.omar.voxa.support.TestSecrets;
import jakarta.validation.constraints.Size;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.RestController;

@WebMvcTest(controllers = GlobalExceptionHandlerTest.ThrowingController.class,
        excludeAutoConfiguration = UserDetailsServiceAutoConfiguration.class)
@Import({SecurityTestConfig.class, GlobalExceptionHandlerTest.ThrowingController.class})
@TestPropertySource(properties = TestSecrets.JWT_SECRET_PROPERTY)
class GlobalExceptionHandlerTest {

    /** The AI consent gate's interceptor is part of the MVC slice; allowed by default (a void mock). */
    @MockitoBean
    private com.omar.voxa.user.AiConsentService aiConsentService;

    private static final String FIXED_TIMESTAMP = "2026-12-05T21:30:00.123Z";

    /** Test-only endpoints: one fails with an internal error, one has a method-validated parameter. */
    @RestController
    @Validated
    static class ThrowingController {
        @GetMapping("/test/boom")
        String boom() {
            throw new IllegalStateException("secret internal detail");
        }

        @GetMapping("/test/validated")
        String validated(@RequestParam @Size(max = 3) String name) {
            return name;
        }
    }

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private JwtService jwtService;

    private String bearer;

    @BeforeEach
    void mintToken() {
        bearer = "Bearer " + jwtService.issueAccessToken(UUID.randomUUID());
    }

    @Test
    void anonymousUnknownPathReturns401Unauthorized() throws Exception {
        // Stage 2 intentionally changed this from 404: without a token every non-public path is a 401.
        mockMvc.perform(get("/api/v1/does-not-exist"))
                .andExpect(status().isUnauthorized())
                .andExpect(header().string(HttpHeaders.WWW_AUTHENTICATE, "Bearer realm=\"voxa\""))
                .andExpect(jsonPath("$.code").value("UNAUTHORIZED"))
                .andExpect(jsonPath("$.message").value("Authentication is required."))
                .andExpect(jsonPath("$.timestamp").value(FIXED_TIMESTAMP));
    }

    @Test
    void authenticatedUnknownPathReturns404WithErrorShape() throws Exception {
        mockMvc.perform(get("/api/v1/does-not-exist").header(HttpHeaders.AUTHORIZATION, bearer))
                .andExpect(status().isNotFound())
                .andExpect(content().contentTypeCompatibleWith(MediaType.APPLICATION_JSON))
                .andExpect(jsonPath("$.code").value("NOT_FOUND"))
                .andExpect(jsonPath("$.message").value("Resource not found."))
                .andExpect(jsonPath("$.timestamp").value(FIXED_TIMESTAMP));
    }

    @Test
    void unsupportedMethodReturns405WithAllowHeader() throws Exception {
        mockMvc.perform(post("/test/boom").header(HttpHeaders.AUTHORIZATION, bearer))
                .andExpect(status().isMethodNotAllowed())
                .andExpect(header().string("Allow", containsString("GET")))
                .andExpect(jsonPath("$.code").value("METHOD_NOT_ALLOWED"))
                .andExpect(jsonPath("$.timestamp").value(FIXED_TIMESTAMP));
    }

    @Test
    void unexpectedExceptionReturnsGeneric500WithoutInternals() throws Exception {
        mockMvc.perform(get("/test/boom").header(HttpHeaders.AUTHORIZATION, bearer))
                .andExpect(status().isInternalServerError())
                .andExpect(jsonPath("$.code").value("INTERNAL_ERROR"))
                .andExpect(jsonPath("$.message").value("An unexpected error occurred."))
                .andExpect(jsonPath("$.timestamp").value(FIXED_TIMESTAMP))
                .andExpect(content().string(not(containsString("secret internal detail"))))
                .andExpect(content().string(not(containsString("IllegalStateException"))))
                .andExpect(content().string(not(containsString("at com.omar"))));
    }

    @Test
    void constraintViolationMessageUsesOnlyTheLeafFieldName() throws Exception {
        mockMvc.perform(get("/test/validated").param("name", "toolong").header(HttpHeaders.AUTHORIZATION, bearer))
                .andExpect(status().isBadRequest())
                .andExpect(jsonPath("$.code").value("VALIDATION_ERROR"))
                .andExpect(jsonPath("$.message").value("name: size must be between 0 and 3"))
                .andExpect(content().string(not(containsString("validated."))))
                .andExpect(content().string(not(containsString("toolong"))));
    }
}

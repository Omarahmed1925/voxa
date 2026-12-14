package com.omar.voxa.health;

import static org.assertj.core.api.Assertions.assertThat;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.get;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.content;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.jsonPath;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.omar.voxa.support.SecurityTestConfig;
import com.omar.voxa.support.TestSecrets;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.boot.autoconfigure.security.servlet.UserDetailsServiceAutoConfiguration;
import org.springframework.boot.test.autoconfigure.web.servlet.WebMvcTest;
import org.springframework.context.annotation.Import;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.http.MediaType;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.web.servlet.MockMvc;

@WebMvcTest(controllers = HealthController.class, excludeAutoConfiguration = UserDetailsServiceAutoConfiguration.class)
@Import(SecurityTestConfig.class)
@TestPropertySource(properties = TestSecrets.JWT_SECRET_PROPERTY)
class HealthControllerTest {

    /** The AI consent gate's interceptor is part of the MVC slice; allowed by default (a void mock). */
    @MockitoBean
    private com.omar.voxa.user.AiConsentService aiConsentService;

    @Autowired
    private MockMvc mockMvc;

    @Value("${voxa.version}")
    private String configuredVersion;

    @Test
    void healthReturnsUpWithVersionAndServerTimeWithoutAToken() throws Exception {
        mockMvc.perform(get("/api/v1/health"))
                .andExpect(status().isOk())
                .andExpect(content().contentTypeCompatibleWith(MediaType.APPLICATION_JSON))
                .andExpect(jsonPath("$.status").value("UP"))
                .andExpect(jsonPath("$.version").value(configuredVersion))
                .andExpect(jsonPath("$.time").value("2026-12-05T21:30:00.123Z"));
    }

    @Test
    void healthIgnoresAGarbageAuthorizationHeader() throws Exception {
        // Public endpoints ignore a bad token instead of rejecting the request.
        mockMvc.perform(get("/api/v1/health").header("Authorization", "Bearer not-a-jwt"))
                .andExpect(status().isOk())
                .andExpect(jsonPath("$.status").value("UP"));
    }

    @Test
    void configuredVersionIsFilteredFromThePom() {
        // Guards against '@project.version@' reaching clients if resource filtering ever breaks.
        assertThat(configuredVersion).matches("\\d+\\.\\d+\\.\\d+.*");
    }
}

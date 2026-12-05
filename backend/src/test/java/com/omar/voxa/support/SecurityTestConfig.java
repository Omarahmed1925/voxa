package com.omar.voxa.support;

import com.omar.voxa.config.SecurityConfig;
import java.time.Clock;
import java.time.ZoneOffset;
import org.springframework.boot.test.context.TestConfiguration;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Import;

/**
 * Shared setup for every {@code @WebMvcTest}: the real security chain (JWT filter, entry point, access-denied
 * handler) and a fixed {@link Clock}. Tests also add {@code @TestPropertySource(properties =
 * TestSecrets.JWT_SECRET_PROPERTY)} and exclude {@code UserDetailsServiceAutoConfiguration}.
 */
@TestConfiguration(proxyBeanMethods = false)
@Import(SecurityConfig.class)
public class SecurityTestConfig {

    @Bean
    Clock clock() {
        return Clock.fixed(TestSecrets.FIXED_NOW, ZoneOffset.UTC);
    }
}

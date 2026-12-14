package com.omar.voxa.config;

import static org.assertj.core.api.Assertions.assertThat;

import java.io.IOException;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.boot.env.YamlPropertySourceLoader;
import org.springframework.core.env.PropertySource;
import org.springframework.core.io.ClassPathResource;

/**
 * Spec 010 (009 carry-forward): the explicit {@code prod} profile turns the API explorer off while the default
 * documents keep it on for dev and the OpenAPI sync test.
 */
class ProfileConfigTest {

    private static List<PropertySource<?>> documents() throws IOException {
        return new YamlPropertySourceLoader().load("application.yml", new ClassPathResource("application.yml"));
    }

    private static PropertySource<?> document(String profile) throws IOException {
        return documents().stream()
                .filter(doc -> profile.equals(doc.getProperty("spring.config.activate.on-profile")))
                .findFirst().orElseThrow();
    }

    @Test
    void prodTurnsTheApiExplorerOffAndDefaultsKeepItOn() throws IOException {
        PropertySource<?> prod = document("prod");
        assertThat(prod.getProperty("springdoc.api-docs.enabled")).isEqualTo(false);
        assertThat(prod.getProperty("springdoc.swagger-ui.enabled")).isEqualTo(false);

        PropertySource<?> common = documents().getFirst();
        assertThat(common.getProperty("spring.config.activate.on-profile")).isNull();
        assertThat(common.getProperty("springdoc.api-docs.enabled")).isEqualTo(true);
        // prod takes every connection setting from the environment (no localhost default).
        assertThat(String.valueOf(prod.getProperty("spring.datasource.url"))).doesNotContain("localhost");
    }
}

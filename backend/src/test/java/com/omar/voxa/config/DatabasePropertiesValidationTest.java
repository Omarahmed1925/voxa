package com.omar.voxa.config;

import static org.assertj.core.api.Assertions.assertThat;
import static org.junit.jupiter.api.Assumptions.assumeTrue;

import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.boot.test.context.assertj.AssertableApplicationContext;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.context.annotation.Configuration;

/** AC4.2: missing datasource env vars fail with a message that names the variable. */
class DatabasePropertiesValidationTest {

    private static final String URL = "spring.datasource.url=jdbc:postgresql://localhost:5432/voxa";
    private static final String USERNAME = "spring.datasource.username=voxa";
    private static final String PASSWORD = "spring.datasource.password=test-only-db-password";
    private static final String HINT = "Outside docker compose, export it (see .env.example).";

    @Configuration(proxyBeanMethods = false)
    @EnableConfigurationProperties(DatabaseProperties.class)
    static class DbConfig {
    }

    private final ApplicationContextRunner runner = new ApplicationContextRunner().withUserConfiguration(DbConfig.class);

    private static String failureText(AssertableApplicationContext context) {
        List<String> messages = new ArrayList<>();
        for (Throwable t = context.getStartupFailure(); t != null; t = t.getCause()) {
            messages.add(String.valueOf(t.getMessage()));
        }
        return String.join("\n", messages);
    }

    private static void assumeUnset(String... envVars) {
        for (String envVar : envVars) {
            assumeTrue(System.getenv(envVar) == null, envVar + " is set in this environment");
        }
    }

    @Test
    void completeSettingsPass() {
        runner.withPropertyValues(URL, USERNAME, PASSWORD).run(context -> {
            assertThat(context).hasNotFailed();
            assertThat(context).hasSingleBean(DatabaseProperties.class);
        });
    }

    @Test
    void missingPasswordNamesDbPassword() {
        runner.withPropertyValues(URL, USERNAME).run(context -> {
            assertThat(context).hasFailed();
            assertThat(failureText(context))
                    .contains("DB_PASSWORD is not set (spring.datasource.password). " + HINT);
        });
    }

    @Test
    void unresolvedPasswordPlaceholderNamesDbPassword() {
        // application.yml has password: ${DB_PASSWORD}; lenient binding keeps the literal when it is unset.
        assumeUnset("DB_PASSWORD");
        runner.withPropertyValues(URL, USERNAME, "spring.datasource.password=${DB_PASSWORD}").run(context -> {
            assertThat(context).hasFailed();
            assertThat(failureText(context))
                    .contains("DB_PASSWORD is not set (spring.datasource.password). " + HINT);
        });
    }

    @Test
    void unresolvedUsernameNamesDbUsername() {
        assumeUnset("DB_USERNAME");
        runner.withPropertyValues(URL, "spring.datasource.username=${DB_USERNAME}", PASSWORD).run(context -> {
            assertThat(context).hasFailed();
            assertThat(failureText(context))
                    .contains("DB_USERNAME is not set (spring.datasource.username). " + HINT);
        });
    }

    @Test
    void prodStyleUrlNamesEachUnsetVariable() {
        assumeUnset("DB_HOST", "DB_PORT", "DB_NAME");
        runner.withPropertyValues("spring.datasource.url=jdbc:postgresql://${DB_HOST}:${DB_PORT}/${DB_NAME}",
                USERNAME, PASSWORD).run(context -> {
                    assertThat(context).hasFailed();
                    assertThat(failureText(context))
                            .contains("DB_HOST is not set (spring.datasource.url)")
                            .contains("DB_PORT is not set (spring.datasource.url)")
                            .contains("DB_NAME is not set (spring.datasource.url)");
                });
    }

    @Test
    void missingUrlIsReported() {
        runner.withPropertyValues(USERNAME, PASSWORD).run(context -> {
            assertThat(context).hasFailed();
            assertThat(failureText(context)).contains("is not set (spring.datasource.url)");
        });
    }

    @Test
    void toStringNeverShowsThePassword() {
        assertThat(new DatabaseProperties("jdbc:x", "voxa", "test-only-db-password").toString())
                .doesNotContain("test-only-db-password");
    }
}

package com.omar.voxa.config;

import static org.assertj.core.api.Assertions.assertThat;

import com.omar.voxa.security.JwtProperties;
import com.omar.voxa.security.JwtService;
import java.time.Clock;
import java.util.ArrayList;
import java.util.List;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.boot.context.properties.EnableConfigurationProperties;
import org.springframework.boot.test.context.assertj.AssertableApplicationContext;
import org.springframework.boot.test.context.runner.ApplicationContextRunner;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.context.annotation.Bean;
import org.springframework.context.annotation.Configuration;
import org.springframework.core.env.Environment;

/** AC4.2: the JWT secret fails fast in every profile; the .env.example placeholder only passes in dev. */
@ExtendWith(OutputCaptureExtension.class)
class JwtPropertiesValidationTest {

    private static final String PLACEHOLDER = "change-me-to-a-long-random-string";
    private static final String GENERATE_HINT = "Generate one with: openssl rand -base64 48";

    @Configuration(proxyBeanMethods = false)
    @EnableConfigurationProperties(JwtProperties.class)
    static class JwtConfig {
        @Bean
        Clock clock() {
            return Clock.systemUTC();
        }

        @Bean
        JwtService jwtService(JwtProperties properties, Clock clock, Environment environment) {
            return new JwtService(properties, clock, environment);
        }
    }

    private static ApplicationContextRunner runner(String profile) {
        return new ApplicationContextRunner()
                .withInitializer(context -> context.getEnvironment().setActiveProfiles(profile))
                .withUserConfiguration(JwtConfig.class)
                .withPropertyValues("voxa.jwt.access-token-ttl=PT15M", "voxa.jwt.refresh-token-ttl=P30D");
    }

    /** Messages of the whole cause chain, i.e. everything a startup failure could print. */
    private static String failureText(AssertableApplicationContext context) {
        List<String> messages = new ArrayList<>();
        for (Throwable t = context.getStartupFailure(); t != null; t = t.getCause()) {
            messages.add(String.valueOf(t.getMessage()));
        }
        return String.join("\n", messages);
    }

    @ParameterizedTest
    @ValueSource(strings = {"dev", "prod"})
    void blankSecretFailsInEveryProfile(String profile) {
        runner(profile).withPropertyValues("voxa.jwt.secret=").run(context -> {
            assertThat(context).hasFailed();
            assertThat(failureText(context)).contains("JWT_SECRET is not set (voxa.jwt.secret). " + GENERATE_HINT);
        });
    }

    @ParameterizedTest
    @ValueSource(strings = {"dev", "prod"})
    void unresolvedPlaceholderLiteralFailsInEveryProfile(String profile) {
        // What lenient binding leaves behind when the variable is unset (a name no environment defines).
        runner(profile).withPropertyValues("voxa.jwt.secret=${VOXA_TEST_SURELY_UNSET_JWT_SECRET}").run(context -> {
            assertThat(context).hasFailed();
            assertThat(failureText(context))
                    .contains("JWT_SECRET is not set (voxa.jwt.secret still holds an unresolved placeholder). "
                            + GENERATE_HINT);
        });
    }

    @ParameterizedTest
    @ValueSource(strings = {"dev", "prod"})
    void secretOf31BytesFailsInEveryProfileWithoutPrintingIt(String profile) {
        String secret = "s".repeat(31);
        runner(profile).withPropertyValues("voxa.jwt.secret=" + secret).run(context -> {
            assertThat(context).hasFailed();
            assertThat(failureText(context))
                    .contains("JWT_SECRET (voxa.jwt.secret) must be at least 32 bytes (256 bits) for HS256. "
                            + GENERATE_HINT)
                    .doesNotContain(secret);
        });
    }

    @Test
    void lengthIsCountedInUtf8Bytes() {
        // 16 characters, 32 bytes: passes.
        runner("prod").withPropertyValues("voxa.jwt.secret=" + "é".repeat(16))
                .run(context -> assertThat(context).hasNotFailed());
    }

    @ParameterizedTest
    @ValueSource(strings = {"dev", "prod"})
    void secretOf32BytesStarts(String profile) {
        runner(profile).withPropertyValues("voxa.jwt.secret=" + "s".repeat(32)).run(context -> {
            assertThat(context).hasNotFailed();
            assertThat(context).hasSingleBean(JwtService.class);
        });
    }

    @Test
    void nonPositiveTtlFails() {
        runner("dev").withPropertyValues("voxa.jwt.secret=" + "s".repeat(32), "voxa.jwt.access-token-ttl=PT0S")
                .run(context -> {
                    assertThat(context).hasFailed();
                    assertThat(failureText(context)).contains("JWT_ACCESS_TOKEN_TTL (voxa.jwt.access-token-ttl) "
                            + "must be a positive duration");
                });
    }

    @Test
    void placeholderIsRefusedInProd(CapturedOutput output) {
        runner("prod").withPropertyValues("voxa.jwt.secret=" + PLACEHOLDER).run(context -> {
            assertThat(context).hasFailed();
            assertThat(failureText(context))
                    .contains("JWT_SECRET is the .env.example placeholder; the prod profile refuses it.")
                    .doesNotContain(PLACEHOLDER);
        });
        assertThat(output.getAll()).doesNotContain(PLACEHOLDER);
    }

    @Test
    void placeholderIsAcceptedInDevWithOneWarningThatOmitsTheValue(CapturedOutput output) {
        runner("dev").withPropertyValues("voxa.jwt.secret=" + PLACEHOLDER).run(context -> {
            assertThat(context).hasNotFailed();
            assertThat(context).hasSingleBean(JwtService.class);
        });
        String warning = "JWT_SECRET is the .env.example placeholder - local development only.";
        assertThat(output.getAll()).contains(warning).doesNotContain(PLACEHOLDER);
        assertThat(output.getAll().split(java.util.regex.Pattern.quote(warning), -1)).hasSize(2);
    }

    @Test
    void anyChangeMeValueCountsAsThePlaceholder() {
        runner("prod").withPropertyValues("voxa.jwt.secret=CHANGE-ME-please-to-something-long-enough")
                .run(context -> assertThat(context).hasFailed());
    }

    @Test
    void placeholderIsRefusedInProfilesOtherThanDev() {
        runner("staging").withPropertyValues("voxa.jwt.secret=" + PLACEHOLDER).run(context -> {
            assertThat(context).hasFailed();
            assertThat(failureText(context)).contains("only the dev profile accepts it");
        });
    }

    @Test
    void toStringNeverShowsTheSecret() {
        String secret = "s".repeat(40);
        assertThat(new JwtProperties(secret, java.time.Duration.ofMinutes(15), java.time.Duration.ofDays(30)).toString())
                .doesNotContain(secret);
    }
}

package com.omar.voxa;

import com.omar.voxa.support.TestSecrets;
import org.springframework.boot.test.context.SpringBootTest;
import org.springframework.boot.testcontainers.service.connection.ServiceConnection;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.testcontainers.containers.PostgreSQLContainer;

/**
 * Base for the {@code *IntegrationTest} classes: the full app against a real {@code postgres:16-alpine}
 * (the image docker compose uses).
 *
 * <p>One static container is started once and shared by every subclass (and their cached Spring context).
 * There is deliberately no {@code disabledWithoutDocker}: without Docker these tests fail loudly, so CI can
 * never skip them silently.
 */
@SpringBootTest(webEnvironment = SpringBootTest.WebEnvironment.RANDOM_PORT)
// Every test registers its users from 127.0.0.1: the per-IP auth limit (spec 008) is lifted here and tested with its
// real values in AuthThrottleIntegrationTest.
// Each cached context's pool shrinks to 2 idle connections after 10 s, so up to 32 cached contexts do not hold 10
// connections each (ConnectionHygieneIntegrationTest).
@TestPropertySource(properties = {TestSecrets.JWT_SECRET_PROPERTY, "voxa.auth.rate-limit.ip-max-attempts=100000",
        "voxa.auth.rate-limit.ip48-max-attempts=1000000", "spring.datasource.hikari.minimum-idle=2",
        "spring.datasource.hikari.idle-timeout=10000"})
public abstract class PostgresIntegrationTestBase {

    /**
     * Same server setting as docker compose: {@code log_error_verbosity=terse} keeps the DETAIL line (which can
     * hold row values such as emails) out of the Postgres server log. fsync=off is the Testcontainers default.
     * max_connections=400: every cached Spring context (up to 32, see {@code spring.test.context.cache.maxSize})
     * keeps its own pool (up to 10 under load, 2 when idle), which outgrew the default 100 ("too many clients") once
     * stage 8 added contexts. 400 is headroom for 32 x 10; ConnectionHygieneIntegrationTest asserts the suite stays
     * under half of it and that pools return to idle.
     */
    @ServiceConnection
    protected static final PostgreSQLContainer<?> POSTGRES = new PostgreSQLContainer<>("postgres:16-alpine")
            .withCommand("postgres", "-c", "fsync=off", "-c", "log_error_verbosity=terse",
                    "-c", "max_connections=400");

    static {
        POSTGRES.start();
    }

    /**
     * {@code @ServiceConnection} supplies the actual connection. The same values are also exposed as
     * {@code spring.datasource.*}, because {@code DatabaseProperties} checks those at startup (AC4.2) and
     * would otherwise see the unresolved {@code ${DB_PASSWORD}} from application.yml.
     */
    @DynamicPropertySource
    static void datasourceProperties(DynamicPropertyRegistry registry) {
        registry.add("spring.datasource.url", POSTGRES::getJdbcUrl);
        registry.add("spring.datasource.username", POSTGRES::getUsername);
        registry.add("spring.datasource.password", POSTGRES::getPassword);
    }
}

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
@TestPropertySource(properties = TestSecrets.JWT_SECRET_PROPERTY)
public abstract class PostgresIntegrationTestBase {

    /**
     * Same server setting as docker compose: {@code log_error_verbosity=terse} keeps the DETAIL line (which can
     * hold row values such as emails) out of the Postgres server log. fsync=off is the Testcontainers default.
     */
    @ServiceConnection
    protected static final PostgreSQLContainer<?> POSTGRES = new PostgreSQLContainer<>("postgres:16-alpine")
            .withCommand("postgres", "-c", "fsync=off", "-c", "log_error_verbosity=terse");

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

package com.omar.voxa;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * AC4.4: Flyway V1 + V2 and Hibernate {@code ddl-auto: validate} against real Postgres 16. The context
 * starting at all proves validate accepted the entities against the migrated schema.
 */
class SchemaMigrationIntegrationTest extends PostgresIntegrationTestBase {

    @Autowired
    private JdbcTemplate jdbc;

    @Test
    void flywayAppliedV1AndV2Successfully() {
        List<Map<String, Object>> rows = jdbc.queryForList(
                "select version, success from flyway_schema_history where version is not null order by installed_rank");

        assertThat(rows).extracting(row -> row.get("version")).containsExactly("1", "2");
        assertThat(rows).extracting(row -> row.get("success")).containsOnly(true);
    }

    @Test
    void serverIsPostgres16() {
        assertThat(jdbc.queryForObject("show server_version", String.class)).startsWith("16.");
    }

    @Test
    void indexesExist() {
        List<String> indexes = jdbc.queryForList(
                "select indexname from pg_indexes where tablename in ('users', 'refresh_tokens')", String.class);

        assertThat(indexes).contains("ux_users_email_lower", "ix_refresh_tokens_user_id",
                "uq_refresh_tokens_token_hash");
    }

    @Test
    void columnTypesAreUuidAndTimestamptz() {
        assertThat(columnType("users", "id")).isEqualTo("uuid");
        assertThat(columnType("users", "created_at")).isEqualTo("timestamp with time zone");
        assertThat(columnType("refresh_tokens", "user_id")).isEqualTo("uuid");
        assertThat(columnType("refresh_tokens", "expires_at")).isEqualTo("timestamp with time zone");
        assertThat(columnType("refresh_tokens", "id")).isEqualTo("bigint");
    }

    @Test
    void emailUniquenessIgnoresLetterCase() {
        String local = "case-" + UUID.randomUUID();
        insertUser(local + "@X.io");

        assertThatThrownBy(() -> insertUser(local + "@x.io")).isInstanceOf(DataIntegrityViolationException.class)
                .hasMessageContaining("ux_users_email_lower");
    }

    @Test
    void displayNameLengthIsCheckedInCodePoints() {
        assertThatThrownBy(() -> jdbc.update("insert into users (id, email, password_hash, display_name) "
                + "values (?, ?, 'x', 'A')", UUID.randomUUID(), "short-" + UUID.randomUUID() + "@x.io"))
                .isInstanceOf(DataIntegrityViolationException.class)
                .hasMessageContaining("ck_users_display_name_length");
    }

    @Test
    void deletingAUserCascadesToItsRefreshTokens() {
        UUID userId = insertUser("cascade-" + UUID.randomUUID() + "@x.io");
        jdbc.update("insert into refresh_tokens (user_id, token_hash, expires_at) values (?, ?, now() + interval '1 day')",
                userId, "a".repeat(64));
        assertThat(tokenCount(userId)).isEqualTo(1);

        jdbc.update("delete from users where id = ?", userId);

        assertThat(tokenCount(userId)).isZero();
    }

    @Test
    void tokenHashMustBe64Characters() {
        UUID userId = insertUser("hash-" + UUID.randomUUID() + "@x.io");

        assertThatThrownBy(() -> jdbc.update(
                "insert into refresh_tokens (user_id, token_hash, expires_at) values (?, 'short', now())", userId))
                .isInstanceOf(DataIntegrityViolationException.class)
                .hasMessageContaining("ck_refresh_tokens_token_hash_length");
    }

    private UUID insertUser(String email) {
        UUID id = UUID.randomUUID();
        jdbc.update("insert into users (id, email, password_hash, display_name) values (?, ?, 'x', 'Al')", id, email);
        return id;
    }

    private Integer tokenCount(UUID userId) {
        return jdbc.queryForObject("select count(*) from refresh_tokens where user_id = ?", Integer.class, userId);
    }

    private String columnType(String table, String column) {
        return jdbc.queryForObject("select data_type from information_schema.columns "
                + "where table_schema = 'public' and table_name = ? and column_name = ?", String.class, table, column);
    }
}

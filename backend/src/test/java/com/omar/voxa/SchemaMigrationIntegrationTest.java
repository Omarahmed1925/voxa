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
 * AC4.4: Flyway V1..V3 and Hibernate {@code ddl-auto: validate} against real Postgres 16. The context
 * starting at all proves validate accepted the entities against the migrated schema.
 */
class SchemaMigrationIntegrationTest extends PostgresIntegrationTestBase {

    @Autowired
    private JdbcTemplate jdbc;

    @Test
    void flywayAppliedV1ToV4Successfully() {
        List<Map<String, Object>> rows = jdbc.queryForList(
                "select version, success from flyway_schema_history where version is not null order by installed_rank");

        assertThat(rows).extracting(row -> row.get("version")).containsExactly("1", "2", "3", "4");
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

    @Test
    void conversationIndexServesTheOwnersNewestFirstList() {
        String definition = jdbc.queryForObject(
                "select indexdef from pg_indexes where indexname = 'ix_conversations_user_updated'", String.class);

        assertThat(definition).contains("(user_id, updated_at DESC, id DESC)");
        assertThat(columnType("conversations", "id")).isEqualTo("uuid");
        assertThat(columnType("conversations", "user_id")).isEqualTo("uuid");
        assertThat(columnType("conversations", "updated_at")).isEqualTo("timestamp with time zone");
    }

    @Test
    void conversationTitleLengthIsCheckedInCodePoints() {
        UUID userId = insertUser("title-" + UUID.randomUUID() + "@x.io");

        assertThatThrownBy(() -> insertConversation(userId, ""))
                .isInstanceOf(DataIntegrityViolationException.class)
                .hasMessageContaining("ck_conversations_title_length");
        assertThatThrownBy(() -> insertConversation(userId, "a".repeat(101)))
                .isInstanceOf(DataIntegrityViolationException.class);
        // 100 code points, 10 of them emoji (20 UTF-16 chars): accepted.
        insertConversation(userId, "😀".repeat(10) + "a".repeat(90));
        assertThat(conversationCount(userId)).isEqualTo(1);
    }

    @Test
    void deletingAUserCascadesToItsConversations() {
        UUID userId = insertUser("conv-cascade-" + UUID.randomUUID() + "@x.io");
        insertConversation(userId, "Gone with the user");

        jdbc.update("delete from users where id = ?", userId);

        assertThat(conversationCount(userId)).isZero();
    }

    @Test
    void messageIndexAndChecksExistAndCascadeFromConversation() {
        assertThat(jdbc.queryForObject(
                "select indexdef from pg_indexes where indexname = 'ix_messages_conversation_created'", String.class))
                .contains("(conversation_id, created_at DESC, id DESC)");
        UUID userId = insertUser("msg-" + UUID.randomUUID() + "@x.io");
        UUID conversationId = UUID.randomUUID();
        jdbc.update("insert into conversations (id, user_id, title) values (?, ?, 'c')", conversationId, userId);

        assertThatThrownBy(() -> insertMessage(conversationId, "SYSTEM", "x"))
                .isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("ck_messages_role");
        assertThatThrownBy(() -> insertMessage(conversationId, "USER", ""))
                .isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("ck_messages_content_length");
        assertThatThrownBy(() -> insertMessage(conversationId, "USER", "a".repeat(8001)))
                .isInstanceOf(DataIntegrityViolationException.class);
        insertMessage(conversationId, "USER", "😀".repeat(8000));
        assertThat(jdbc.queryForObject("select type from messages where conversation_id = ?", String.class,
                conversationId)).isEqualTo("TEXT");

        jdbc.update("delete from conversations where id = ?", conversationId);
        assertThat(jdbc.queryForObject("select count(*) from messages where conversation_id = ?", Integer.class,
                conversationId)).isZero();
    }

    private void insertMessage(UUID conversationId, String role, String content) {
        jdbc.update("insert into messages (id, conversation_id, role, content, created_at) values (?, ?, ?, ?, now())",
                UUID.randomUUID(), conversationId, role, content);
    }

    private void insertConversation(UUID userId, String title) {
        jdbc.update("insert into conversations (id, user_id, title) values (?, ?, ?)", UUID.randomUUID(), userId,
                title);
    }

    private Integer conversationCount(UUID userId) {
        return jdbc.queryForObject("select count(*) from conversations where user_id = ?", Integer.class, userId);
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

package com.omar.voxa;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import java.util.List;
import java.util.Map;
import java.util.UUID;
import javax.sql.DataSource;
import org.flywaydb.core.Flyway;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.dao.DataIntegrityViolationException;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * AC4.4: Flyway V1..V6 and Hibernate {@code ddl-auto: validate} against real Postgres 16. The context
 * starting at all proves validate accepted the entities against the migrated schema.
 */
class SchemaMigrationIntegrationTest extends PostgresIntegrationTestBase {

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private DataSource dataSource;

    @Test
    void flywayAppliedV1ToV10Successfully() {
        List<Map<String, Object>> rows = jdbc.queryForList(
                "select version, success from flyway_schema_history where version is not null order by installed_rank");

        assertThat(rows).extracting(row -> row.get("version")).containsExactly("1", "2", "3", "4", "5", "6", "7", "8", "9",
                "10");
        assertThat(rows).extracting(row -> row.get("success")).containsOnly(true);
    }

    /** Security review: V8 per-email lockout table keyed on a 32-byte hash, never a clear email. */
    @Test
    void v8LoginFailuresHoldsOnlyHashes() {
        assertThat(columnType("login_failures", "email_hash")).isEqualTo("bytea");
        assertThat(columnType("login_failures", "locked_until")).isEqualTo("timestamp with time zone");
        org.assertj.core.api.Assertions.assertThatThrownBy(() -> jdbc.update(
                "insert into login_failures (email_hash, failures, window_start) values (?, 1, now())",
                (Object) "a@b.co".getBytes(java.nio.charset.StandardCharsets.UTF_8)))
                .isInstanceOf(org.springframework.dao.DataIntegrityViolationException.class);
    }

    /**
     * Stage 9 security review: V9 keys lockout rows on (email hash, source hash). A V8 row becomes the per-email row
     * (empty source hash); a source hash is 32 bytes or empty, never a clear address.
     */
    @Test
    void v9KeepsV8RowsAsPerEmailRowsAndHoldsOnlyHashedSources() {
        String schema = "upgrade_" + UUID.randomUUID().toString().replace("-", "");
        try {
            Flyway.configure().dataSource(dataSource).schemas(schema).createSchemas(true)
                    .locations("classpath:db/migration").target("8").load().migrate();
            byte[] email = new byte[32];
            email[0] = 7;
            jdbc.update("insert into " + schema + ".login_failures (email_hash, failures, window_start, locked_until) "
                    + "values (?, 5, now(), now() + interval '10 minutes')", (Object) email);

            var result = Flyway.configure().dataSource(dataSource).schemas(schema)
                    .locations("classpath:db/migration").load().migrate();

            assertThat(result.success).isTrue();
            String table = schema + ".login_failures";
            assertThat(jdbc.queryForObject("select octet_length(source_hash) from " + table + " where email_hash = ?",
                    Integer.class, (Object) email)).isZero();
            byte[] source = new byte[32];
            jdbc.update("insert into " + table + " (email_hash, source_hash, failures, window_start) "
                    + "values (?, ?, 1, now())", email, source);
            assertThat(jdbc.queryForObject("select count(*) from " + table, Integer.class)).isEqualTo(2);
            assertThatThrownBy(() -> jdbc.update("insert into " + table + " (email_hash, source_hash, failures, "
                    + "window_start) values (?, ?, 1, now())", email, "10.0.0.1".getBytes(
                    java.nio.charset.StandardCharsets.UTF_8)))
                    .isInstanceOf(DataIntegrityViolationException.class)
                    .hasMessageContaining("ck_login_failures_source_hash");
            // Known-good sources hold 32-byte keyed hashes only.
            assertThatThrownBy(() -> jdbc.update("insert into " + schema + ".login_known_sources (email_hash, "
                    + "source_hash, last_success_at) values (?, ?, now())", email, "10.0.0.1".getBytes(
                    java.nio.charset.StandardCharsets.UTF_8)))
                    .isInstanceOf(DataIntegrityViolationException.class)
                    .hasMessageContaining("ck_login_known_sources_source_hash");
        } finally {
            jdbc.execute("drop schema if exists " + schema + " cascade");
        }
    }

    /**
     * Spec 010 AC1, AC6: V10 applies on top of V9 data (existing users have no consent), and content_reports keeps
     * references only: a message or image delete nulls them, a user delete removes the reports, one row per (user,
     * message), and kind, reason, status and note length are checked.
     */
    @Test
    void v10AddsConsentColumnsAndContentReports() {
        String schema = "upgrade_" + UUID.randomUUID().toString().replace("-", "");
        try {
            Flyway.configure().dataSource(dataSource).schemas(schema).createSchemas(true)
                    .locations("classpath:db/migration").target("9").load().migrate();
            UUID userId = UUID.randomUUID();
            jdbc.update("insert into " + schema + ".users (id, email, password_hash, display_name) "
                    + "values (?, ?, 'x', 'Al')", userId, "v10-" + userId + "@example.com");

            assertThat(Flyway.configure().dataSource(dataSource).schemas(schema)
                    .locations("classpath:db/migration").load().migrate().success).isTrue();
            assertThat(jdbc.queryForMap("select ai_consent_at, ai_consent_version from " + schema
                    + ".users where id = ?", userId)).containsEntry("ai_consent_at", null)
                    .containsEntry("ai_consent_version", null);
            // Both consent columns are set together, with a version of at least 1.
            assertThatThrownBy(() -> jdbc.update("update " + schema + ".users set ai_consent_version = 1 where id = ?",
                    userId)).isInstanceOf(DataIntegrityViolationException.class)
                    .hasMessageContaining("ck_users_ai_consent");
            assertThatThrownBy(() -> jdbc.update("update " + schema + ".users set ai_consent_version = 0, "
                    + "ai_consent_at = now() where id = ?", userId))
                    .isInstanceOf(DataIntegrityViolationException.class);

            UUID conversationId = UUID.randomUUID();
            jdbc.update("insert into " + schema + ".conversations (id, user_id, title) values (?, ?, 'T')",
                    conversationId, userId);
            UUID messageId = UUID.randomUUID();
            jdbc.update("insert into " + schema + ".messages (id, conversation_id, role, content, type, image_url, "
                    + "created_at) values (?, ?, 'ASSISTANT', 'p', 'IMAGE', '/x', now())", messageId, conversationId);
            UUID imageId = UUID.randomUUID();
            jdbc.update("insert into " + schema + ".images (id, user_id, conversation_id, message_id, mime_type, "
                    + "byte_size, storage_key, created_at) values (?, ?, ?, ?, 'image/png', 10, ?, now())", imageId,
                    userId, conversationId, messageId, imageId + ".png");
            String reports = schema + ".content_reports";
            String insert = "insert into " + reports + " (id, user_id, message_id, image_id, kind, reason, note, "
                    + "created_at) values (?, ?, ?, ?, ?, ?, ?, now())";
            jdbc.update(insert, UUID.randomUUID(), userId, messageId, imageId, "IMAGE", "SEXUAL", null);
            assertThat(jdbc.queryForObject("select status from " + reports, String.class)).isEqualTo("OPEN");
            assertThatThrownBy(() -> jdbc.update(insert, UUID.randomUUID(), userId, messageId, null, "REPLY", "OTHER",
                    null)).isInstanceOf(DataIntegrityViolationException.class)
                    .hasMessageContaining("ux_content_reports_user_message");
            for (Object[] bad : List.<Object[]>of(new Object[] {"TEXT", "OTHER", null},
                    new Object[] {"REPLY", "RUDE", null}, new Object[] {"REPLY", "OTHER", "x".repeat(501)},
                    new Object[] {"REPLY", "OTHER", ""})) {
                assertThatThrownBy(() -> jdbc.update(insert, UUID.randomUUID(), userId, null, null, bad[0], bad[1],
                        bad[2])).isInstanceOf(DataIntegrityViolationException.class);
            }
            // An image reference needs kind IMAGE.
            assertThatThrownBy(() -> jdbc.update(insert, UUID.randomUUID(), userId, null, imageId, "REPLY", "OTHER",
                    null)).isInstanceOf(DataIntegrityViolationException.class)
                    .hasMessageContaining("ck_content_reports_image_kind");

            // Deleting the conversation (messages, images) keeps the report without references.
            jdbc.update("delete from " + schema + ".conversations where id = ?", conversationId);
            assertThat(jdbc.queryForMap("select message_id, image_id from " + reports))
                    .containsEntry("message_id", null).containsEntry("image_id", null);
            // Deleting the user removes the reports.
            jdbc.update("delete from " + schema + ".users where id = ?", userId);
            assertThat(jdbc.queryForObject("select count(*) from " + reports, Integer.class)).isZero();
            assertThat(jdbc.queryForList("select indexname from pg_indexes where schemaname = ? and tablename = "
                    + "'content_reports'", String.class, schema)).contains("ux_content_reports_user_message",
                    "ix_content_reports_message_id", "ix_content_reports_image_id", "ix_content_reports_open");
        } finally {
            jdbc.execute("drop schema if exists " + schema + " cascade");
        }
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

    @Test
    void clientMessageIdIsUniquePerConversationOnlyWhenSet() {
        assertThat(jdbc.queryForObject("select indexdef from pg_indexes where indexname = "
                + "'ux_messages_conversation_client_message'", String.class))
                .contains("UNIQUE").contains("(conversation_id, client_message_id)")
                .contains("WHERE (client_message_id IS NOT NULL)");
        assertThat(columnType("messages", "client_message_id")).isEqualTo("uuid");
        UUID userId = insertUser("cmid-" + UUID.randomUUID() + "@x.io");
        UUID first = UUID.randomUUID();
        UUID second = UUID.randomUUID();
        jdbc.update("insert into conversations (id, user_id, title) values (?, ?, 'c')", first, userId);
        jdbc.update("insert into conversations (id, user_id, title) values (?, ?, 'c')", second, userId);
        UUID clientId = UUID.randomUUID();

        insertMessage(first, "USER", "a", clientId);
        insertMessage(second, "USER", "a", clientId);
        insertMessage(first, "ASSISTANT", "b", null);
        insertMessage(first, "ASSISTANT", "c", null);
        assertThatThrownBy(() -> insertMessage(first, "USER", "again", clientId))
                .isInstanceOf(DataIntegrityViolationException.class)
                .hasMessageContaining("ux_messages_conversation_client_message");
    }

    @Test
    void imagesTableIndexesAndChecks() {
        assertThat(jdbc.queryForObject("select indexdef from pg_indexes where indexname = 'ix_images_user_created'",
                String.class)).contains("(user_id, created_at DESC, id DESC)");
        assertThat(jdbc.queryForObject("select indexdef from pg_indexes where indexname = 'ix_images_conversation_id'",
                String.class)).contains("(conversation_id)");
        assertThat(columnType("images", "id")).isEqualTo("uuid");
        assertThat(columnType("images", "created_at")).isEqualTo("timestamp with time zone");
        UUID userId = insertUser("img-" + UUID.randomUUID() + "@x.io");
        UUID conversationId = UUID.randomUUID();
        jdbc.update("insert into conversations (id, user_id, title) values (?, ?, 'c')", conversationId, userId);

        // IMAGE if and only if image_url is set.
        assertThatThrownBy(() -> jdbc.update("insert into messages (id, conversation_id, role, content, type, "
                + "created_at) values (?, ?, 'ASSISTANT', 'p', 'IMAGE', now())", UUID.randomUUID(), conversationId))
                .isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("ck_messages_image_url");
        assertThatThrownBy(() -> jdbc.update("insert into messages (id, conversation_id, role, content, image_url, "
                + "created_at) values (?, ?, 'ASSISTANT', 'p', '/x', now())", UUID.randomUUID(), conversationId))
                .isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("ck_messages_image_url");
        UUID messageId = UUID.randomUUID();
        UUID imageId = UUID.randomUUID();
        jdbc.update("insert into messages (id, conversation_id, role, content, type, image_url, created_at) "
                + "values (?, ?, 'ASSISTANT', 'p', 'IMAGE', ?, now())", messageId, conversationId,
                "/api/v1/images/" + imageId);
        assertThatThrownBy(() -> insertImage(UUID.randomUUID(), userId, conversationId, messageId, "image/svg+xml"))
                .isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("ck_images_mime_type");
        insertImage(imageId, userId, conversationId, messageId, "image/png");
        assertThatThrownBy(() -> insertImage(UUID.randomUUID(), userId, conversationId, messageId, "image/png"))
                .isInstanceOf(DataIntegrityViolationException.class).hasMessageContaining("uq_images_message_id");

        // The conversation delete cascades to its images.
        jdbc.update("delete from conversations where id = ?", conversationId);
        assertThat(jdbc.queryForObject("select count(*) from images where id = ?", Integer.class, imageId)).isZero();
    }

    /** V6 on a database that already holds V5 data (TEXT rows with and without client ids) passes its CHECK. */
    @Test
    void v6AppliesOnTopOfExistingV5Data() {
        String schema = "upgrade_" + UUID.randomUUID().toString().replace("-", "");
        try {
            Flyway.configure().dataSource(dataSource).schemas(schema).createSchemas(true)
                    .locations("classpath:db/migration").target("5").load().migrate();
            UUID userId = UUID.randomUUID();
            UUID conversationId = UUID.randomUUID();
            jdbc.update("insert into " + schema + ".users (id, email, password_hash, display_name) "
                    + "values (?, 'old@x.io', 'x', 'Ol')", userId);
            jdbc.update("insert into " + schema + ".conversations (id, user_id, title) values (?, ?, 'Old')",
                    conversationId, userId);
            for (int i = 0; i < 3; i++) {
                jdbc.update("insert into " + schema + ".messages (id, conversation_id, role, content, created_at, "
                        + "client_message_id) values (?, ?, ?, 'old text', now(), ?)", UUID.randomUUID(),
                        conversationId, i % 2 == 0 ? "USER" : "ASSISTANT", i == 0 ? UUID.randomUUID() : null);
            }

            var result = Flyway.configure().dataSource(dataSource).schemas(schema)
                    .locations("classpath:db/migration").load().migrate();

            assertThat(result.success).isTrue();
            assertThat(result.targetSchemaVersion).isEqualTo("10");
            assertThat(jdbc.queryForObject("select convalidated from pg_constraint c join pg_namespace n "
                    + "on n.oid = c.connamespace where n.nspname = ? and c.conname = 'ck_messages_image_url'",
                    Boolean.class, schema)).isTrue();
            assertThat(jdbc.queryForObject("select count(*) from " + schema + ".messages", Integer.class))
                    .isEqualTo(3);
        } finally {
            jdbc.execute("drop schema if exists " + schema + " cascade");
        }
    }

    /** Spec 008 AC1: V7 on a database holding V6 data (users, an image turn), then its constraints and cascade. */
    @Test
    void v7AppliesOnTopOfExistingV6DataAndGuardsItsCounts() {
        String schema = "upgrade_" + UUID.randomUUID().toString().replace("-", "");
        try {
            Flyway.configure().dataSource(dataSource).schemas(schema).createSchemas(true)
                    .locations("classpath:db/migration").target("6").load().migrate();
            UUID userId = UUID.randomUUID();
            jdbc.update("insert into " + schema + ".users (id, email, password_hash, display_name) "
                    + "values (?, 'six@x.io', 'x', 'Si')", userId);

            var result = Flyway.configure().dataSource(dataSource).schemas(schema)
                    .locations("classpath:db/migration").load().migrate();

            assertThat(result.success).isTrue();
            assertThat(result.targetSchemaVersion).isEqualTo("10");
            String table = schema + ".usage_counters";
            jdbc.update("insert into " + table + " (user_id, day) values (?, date '2026-12-05')", userId);
            assertThat(jdbc.queryForMap("select chat_count, image_count from " + table)).containsValues(0, 0);
            assertThatThrownBy(() -> jdbc.update("insert into " + table + " (user_id, day) values (?, "
                    + "date '2026-12-05')", userId)).isInstanceOf(DataIntegrityViolationException.class)
                    .hasMessageContaining("pk_usage_counters");
            assertThatThrownBy(() -> jdbc.update("update " + table + " set chat_count = -1"))
                    .isInstanceOf(DataIntegrityViolationException.class)
                    .hasMessageContaining("ck_usage_counters_chat_count");
            assertThatThrownBy(() -> jdbc.update("update " + table + " set image_count = -1"))
                    .isInstanceOf(DataIntegrityViolationException.class)
                    .hasMessageContaining("ck_usage_counters_image_count");
            assertThatThrownBy(() -> jdbc.update("insert into " + table + " (user_id, day) values (?, "
                    + "date '2026-12-05')", UUID.randomUUID())).isInstanceOf(DataIntegrityViolationException.class)
                    .hasMessageContaining("fk_usage_counters_user_id");
            // Deleting the user removes their counters.
            jdbc.update("delete from " + schema + ".users where id = ?", userId);
            assertThat(jdbc.queryForObject("select count(*) from " + table, Integer.class)).isZero();
        } finally {
            jdbc.execute("drop schema if exists " + schema + " cascade");
        }
    }

    private void insertImage(UUID id, UUID userId, UUID conversationId, UUID messageId, String mime) {
        jdbc.update("insert into images (id, user_id, conversation_id, message_id, mime_type, byte_size, storage_key, "
                + "created_at) values (?, ?, ?, ?, ?, 10, ?, now())", id, userId, conversationId, messageId, mime,
                id + ".png");
    }

    private void insertMessage(UUID conversationId, String role, String content, UUID clientMessageId) {
        jdbc.update("insert into messages (id, conversation_id, role, content, created_at, client_message_id) "
                + "values (?, ?, ?, ?, now(), ?)", UUID.randomUUID(), conversationId, role, content, clientMessageId);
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

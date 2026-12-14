package com.omar.voxa.conversation;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.support.TestConsent;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.sql.Timestamp;
import java.time.Instant;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.TestPropertySource;

/**
 * Conversations over real HTTP against Postgres: two users, CRUD, paging with {@code updated_at} ties,
 * cross-user 404 on every verb, cascade on user delete. The whole flow runs with DEBUG logging for the app and
 * Spring MVC, and the captured log must hold no title, token, password or {@code Bearer}.
 */
@ExtendWith(OutputCaptureExtension.class)
@TestPropertySource(properties = {
        "logging.level.com.omar.voxa=DEBUG",
        "logging.level.org.springframework.web=DEBUG"})
class ConversationFlowIntegrationTest extends PostgresIntegrationTestBase {

    private static final String PASSWORD = "conv-flow-pass-7";
    private static final String SENTINEL = "SENTINEL-TITLE-9f3";
    private static final String BASE = "/api/v1/conversations";

    @LocalServerPort
    private int port;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private ObjectMapper objectMapper;

    private final HttpClient http = HttpClient.newHttpClient();

    private record Reply(int status, JsonNode body, String location) {
    }

    private record Account(UUID id, String accessToken) {
    }

    private Reply send(String method, String path, String json, String accessToken)
            throws IOException, InterruptedException {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                .method(method, json == null ? HttpRequest.BodyPublishers.noBody()
                        : HttpRequest.BodyPublishers.ofString(json));
        if (json != null) {
            request.header("Content-Type", "application/json");
        }
        if (accessToken != null) {
            request.header("Authorization", "Bearer " + accessToken);
        }
        HttpResponse<String> response = http.send(request.build(), HttpResponse.BodyHandlers.ofString());
        JsonNode body = response.body().isEmpty() ? null : objectMapper.readTree(response.body());
        return new Reply(response.statusCode(), body, response.headers().firstValue("Location").orElse(null));
    }

    private Account register(String name) throws IOException, InterruptedException {
        String email = name + "-" + UUID.randomUUID() + "@example.com";
        Reply reply = send("POST", "/api/v1/auth/register", "{\"email\":\"" + email + "\",\"password\":\"" + PASSWORD
                + "\",\"displayName\":\"" + name + "\"}", null);
        assertThat(reply.status()).isEqualTo(201);
        return new Account(UUID.fromString(reply.body().at("/user/id").asText()),
                TestConsent.grant(port, reply.body().get("accessToken").asText()));
    }

    private static String titleBody(String title) {
        return "{\"title\":\"" + title + "\"}";
    }

    private Map<String, Object> row(String id) {
        return jdbc.queryForMap("select user_id, title, updated_at from conversations where id = ?::uuid", id);
    }

    @Test
    void twoUsersCrudPagingOwnerScopingAndCascade(CapturedOutput output) throws Exception {
        Account alice = register("Alice");
        Account bob = register("Bob");

        // empty list
        Reply empty = send("GET", BASE, null, alice.accessToken());
        assertThat(empty.status()).isEqualTo(200);
        assertThat(empty.body().get("items")).isEmpty();
        assertThat(empty.body().get("hasNext").asBoolean()).isFalse();

        // create: no body -> "New chat" with Location; sentinel title trimmed
        Reply created = send("POST", BASE, null, alice.accessToken());
        assertThat(created.status()).isEqualTo(201);
        assertThat(created.body().get("title").asText()).isEqualTo("New chat");
        String firstId = created.body().get("id").asText();
        assertThat(created.location()).endsWith(BASE + "/" + firstId);
        Reply sentinel = send("POST", BASE, titleBody("  " + SENTINEL + " "), alice.accessToken());
        assertThat(sentinel.body().get("title").asText()).isEqualTo(SENTINEL);
        String sentinelId = sentinel.body().get("id").asText();
        assertThat(row(sentinelId).get("user_id")).isEqualTo(alice.id());

        // 100 code points with emoji accepted, 101 rejected
        String hundred = "😀".repeat(10) + "a".repeat(90);
        assertThat(send("POST", BASE, titleBody(hundred), alice.accessToken()).status()).isEqualTo(201);
        assertThat(send("POST", BASE, titleBody(hundred + "a"), alice.accessToken()).status()).isEqualTo(400);
        assertThat(send("POST", BASE, titleBody("Untouched by Bob"), alice.accessToken()).status()).isEqualTo(201);
        assertThat(send("POST", BASE, titleBody("Fifth"), alice.accessToken()).status()).isEqualTo(201);

        // ties: three rows share one updated_at, so id DESC decides their order
        Timestamp tie = Timestamp.from(Instant.parse("2026-01-01T00:00:00Z"));
        jdbc.update("update conversations set updated_at = ? where user_id = ? and title in ('New chat', 'Fifth', ?)",
                tie, alice.id(), SENTINEL);
        List<String> expectedOrder = jdbc.queryForList(
                "select id::text from conversations where user_id = ? order by updated_at desc, id desc",
                String.class, alice.id());
        assertThat(expectedOrder).hasSize(5);

        // three pages of size 2: same order, no duplicates, hasNext false only on the last
        List<String> paged = new ArrayList<>();
        for (int page = 0; page < 3; page++) {
            Reply reply = send("GET", BASE + "?page=" + page + "&size=2", null, alice.accessToken());
            assertThat(reply.status()).isEqualTo(200);
            assertThat(reply.body().get("hasNext").asBoolean()).isEqualTo(page < 2);
            reply.body().get("items").forEach(item -> paged.add(item.get("id").asText()));
        }
        assertThat(paged).containsExactlyElementsOf(expectedOrder);
        assertThat(new HashSet<>(paged)).hasSize(5);

        // bad paging
        assertThat(send("GET", BASE + "?size=51", null, alice.accessToken()).status()).isEqualTo(400);
        assertThat(send("GET", BASE + "?size=0", null, alice.accessToken()).status()).isEqualTo(400);
        assertThat(send("GET", BASE + "?page=-1", null, alice.accessToken()).status()).isEqualTo(400);

        // Bob sees none of Alice's rows; every verb on her id is the same 404 as a random id
        assertThat(send("GET", BASE, null, bob.accessToken()).body().get("items")).isEmpty();
        Map<String, Object> before = row(sentinelId);
        String randomId = UUID.randomUUID().toString();
        Reply foreignPatch = send("PATCH", BASE + "/" + sentinelId, titleBody("Mine"), bob.accessToken());
        Reply randomPatch = send("PATCH", BASE + "/" + randomId, titleBody("Mine"), bob.accessToken());
        Reply foreignDelete = send("DELETE", BASE + "/" + sentinelId, null, bob.accessToken());
        Reply randomDelete = send("DELETE", BASE + "/" + randomId, null, bob.accessToken());
        for (Reply notFound : List.of(foreignPatch, randomPatch, foreignDelete, randomDelete)) {
            assertThat(notFound.status()).isEqualTo(404);
            assertThat(notFound.body().get("code").asText()).isEqualTo("CONVERSATION_NOT_FOUND");
            assertThat(notFound.body().get("message").asText()).isEqualTo("Conversation not found.");
            assertThat(notFound.body().size()).isEqualTo(3); // code, message, timestamp: nothing else
            assertThat(notFound.body().toString()).doesNotContain(sentinelId).doesNotContain(randomId);
        }
        assertThat(row(sentinelId)).isEqualTo(before);

        // malformed id -> 400; no token -> 401
        assertThat(send("DELETE", BASE + "/not-a-uuid", null, alice.accessToken()).status()).isEqualTo(400);
        assertThat(send("GET", BASE, null, null).status()).isEqualTo(401);

        // rename: trimmed, updated_at bumped, moves to the top; blank and control characters rejected
        Reply renamed = send("PATCH", BASE + "/" + sentinelId, titleBody(" " + SENTINEL + " v2 "),
                alice.accessToken());
        assertThat(renamed.status()).isEqualTo(200);
        assertThat(renamed.body().get("title").asText()).isEqualTo(SENTINEL + " v2");
        assertThat(((Timestamp) row(sentinelId).get("updated_at")).toInstant()).isAfter(tie.toInstant());
        assertThat(send("GET", BASE + "?size=1", null, alice.accessToken()).body().at("/items/0/id").asText())
                .isEqualTo(sentinelId);
        assertThat(send("PATCH", BASE + "/" + sentinelId, titleBody("  "), alice.accessToken()).status())
                .isEqualTo(400);
        assertThat(send("PATCH", BASE + "/" + sentinelId, titleBody("a\\u0007b"), alice.accessToken()).status())
                .isEqualTo(400);

        // delete is permanent; the second delete is a 404
        assertThat(send("DELETE", BASE + "/" + firstId, null, alice.accessToken()).status()).isEqualTo(204);
        assertThat(send("DELETE", BASE + "/" + firstId, null, alice.accessToken()).status()).isEqualTo(404);
        assertThat(jdbc.queryForObject("select count(*) from conversations where id = ?::uuid", Integer.class,
                firstId)).isZero();

        // deleting the user cascades to the conversations
        jdbc.update("delete from users where id = ?", alice.id());
        assertThat(jdbc.queryForObject("select count(*) from conversations where user_id = ?", Integer.class,
                alice.id())).isZero();

        assertThat(output.getAll()).contains("Conversation " + sentinelId + " created for user " + alice.id());
        assertNoLeaks(output.getAll(), List.of(alice.accessToken(), bob.accessToken()));
    }

    /** Negative control: the same assertion must fail once something does log a title. */
    @Test
    void negativeControlALoggedTitleFailsTheLeakAssertion(CapturedOutput output) {
        LoggerFactory.getLogger("leak-probe").info("Renamed to {}", SENTINEL);

        assertThatThrownBy(() -> assertNoLeaks(output.getAll(), List.of())).isInstanceOf(AssertionError.class)
                .hasMessageContaining(SENTINEL);
    }

    private static void assertNoLeaks(String log, List<String> accessTokens) {
        assertThat(log).doesNotContain(SENTINEL).doesNotContain(PASSWORD).doesNotContain("Bearer ")
                .doesNotContain("eyJ");
        accessTokens.forEach(token -> assertThat(log).doesNotContain(token));
    }
}

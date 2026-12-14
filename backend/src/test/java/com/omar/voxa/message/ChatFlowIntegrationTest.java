package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.ai.AiMessage;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.AiProviderBusyException;
import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.support.TestConsent;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.ArrayList;
import java.util.HashSet;
import java.util.List;
import java.util.Set;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

/**
 * Chat over real HTTP against Postgres with a mocked {@link AiProvider} (never the real Gemini): register,
 * create, chat N times, page through history, failures write nothing, second user gets 404, delete cascades.
 * Runs with DEBUG for the app, Spring web, Hibernate SQL and RestClient loggers; message content and the key
 * must appear in no log line.
 */
@ExtendWith(OutputCaptureExtension.class)
@TestPropertySource(properties = {
        "logging.level.com.omar.voxa=DEBUG",
        "logging.level.org.springframework.web=DEBUG",
        "logging.level.org.hibernate.SQL=DEBUG",
        "voxa.gemini.api-key=SENTINEL-KEY-0c3e"})
class ChatFlowIntegrationTest extends PostgresIntegrationTestBase {

    private static final String PASSWORD = "chat-flow-pass-7";
    private static final String SENTINEL = "SENTINEL-MSG-71b";
    private static final String REPLY_SENTINEL = "SENTINEL-REPLY-e20";
    private static final String KEY = "SENTINEL-KEY-0c3e";

    @LocalServerPort
    private int port;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private ObjectMapper objectMapper;

    @MockitoBean
    private AiProvider aiProvider;

    private final HttpClient http = HttpClient.newHttpClient();

    private record Reply(int status, JsonNode body, String raw, String retryAfter) {
    }

    private Reply send(String method, String path, String json, String token) throws IOException, InterruptedException {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                .method(method, json == null ? HttpRequest.BodyPublishers.noBody()
                        : HttpRequest.BodyPublishers.ofString(json));
        if (json != null) {
            request.header("Content-Type", "application/json");
        }
        if (token != null) {
            request.header("Authorization", "Bearer " + token);
        }
        HttpResponse<String> response = http.send(request.build(), HttpResponse.BodyHandlers.ofString());
        JsonNode body = response.body().isEmpty() ? null : objectMapper.readTree(response.body());
        return new Reply(response.statusCode(), body, response.body(),
                response.headers().firstValue("Retry-After").orElse(null));
    }

    private String register(String name) throws IOException, InterruptedException {
        String email = name + "-" + UUID.randomUUID() + "@example.com";
        Reply reply = send("POST", "/api/v1/auth/register", "{\"email\":\"" + email + "\",\"password\":\"" + PASSWORD
                + "\",\"displayName\":\"" + name + "\"}", null);
        assertThat(reply.status()).isEqualTo(201);
        return TestConsent.grant(port, reply.body().get("accessToken").asText());
    }

    private int count(String conversationId) {
        return jdbc.queryForObject("select count(*) from messages where conversation_id = ?::uuid", Integer.class,
                conversationId);
    }

    @Test
    void chatHistoryPagingFailuresOwnershipAndCascade(CapturedOutput output) throws Exception {
        LoggerFactory.getLogger(ChatFlowIntegrationTest.class).info("chat flow positive control {}", "visible-marker");
        AtomicReference<List<AiMessage>> lastHistory = new AtomicReference<>();
        when(aiProvider.chat(anyString(), any())).thenAnswer(invocation -> {
            List<AiMessage> history = invocation.getArgument(1);
            lastHistory.set(history);
            return REPLY_SENTINEL + " " + history.size();
        });

        String alice = register("alice");
        String bob = register("bob");
        String id = send("POST", "/api/v1/conversations", null, alice).body().get("id").asText();
        String updatedBefore = send("GET", "/api/v1/conversations", null, alice).body().at("/items/0/updatedAt")
                .asText();

        // First chat sets the title from the message.
        Reply first = send("POST", "/api/v1/conversations/" + id + "/chat",
                "{\"content\":\"  " + SENTINEL + " first\\nline \"}", alice);
        assertThat(first.status()).isEqualTo(201);
        assertThat(first.body().at("/userMessage/content").asText()).isEqualTo(SENTINEL + " first\nline");
        assertThat(first.body().at("/conversation/title").asText()).isEqualTo(SENTINEL + " first line");
        assertThat(first.body().at("/conversation/updatedAt").asText()).isNotEqualTo(updatedBefore);
        assertThat(count(id)).isEqualTo(2);

        // A renamed title is never overwritten.
        send("PATCH", "/api/v1/conversations/" + id, "{\"title\":\"Renamed\"}", alice);
        for (int i = 2; i <= 15; i++) {
            Reply reply = send("POST", "/api/v1/conversations/" + id + "/chat", "{\"content\":\"" + SENTINEL + " " + i
                    + "\"}", alice);
            assertThat(reply.status()).isEqualTo(201);
            assertThat(reply.body().at("/conversation/title").asText()).isEqualTo("Renamed");
        }
        assertThat(count(id)).isEqualTo(30);
        // Window: at most 20, chronological, starts with the user, ends with the new message.
        List<AiMessage> window = lastHistory.get();
        assertThat(window).hasSize(19);
        assertThat(window.get(0).role()).isEqualTo(AiMessage.Role.USER);
        assertThat(window.get(window.size() - 1).text()).isEqualTo(SENTINEL + " 15");

        // Provider failures write nothing; busy carries Retry-After; a retry stores exactly one user message.
        doThrow(new AiProviderBusyException(Duration.ofSeconds(9))).when(aiProvider).chat(anyString(), any());
        Reply busy = send("POST", "/api/v1/conversations/" + id + "/chat", "{\"content\":\"" + SENTINEL
                + " retry\"}", alice);
        assertThat(busy.status()).isEqualTo(503);
        assertThat(busy.retryAfter()).isEqualTo("9");
        assertThat(busy.raw()).doesNotContain(SENTINEL);
        doThrow(new AiProviderErrorException("timeout")).when(aiProvider).chat(anyString(), any());
        assertThat(send("POST", "/api/v1/conversations/" + id + "/chat", "{\"content\":\"" + SENTINEL
                + " retry\"}", alice).status()).isEqualTo(502);
        assertThat(count(id)).isEqualTo(30);
        doReturn(REPLY_SENTINEL).when(aiProvider).chat(anyString(), any());
        assertThat(send("POST", "/api/v1/conversations/" + id + "/chat", "{\"content\":\"" + SENTINEL
                + " retry\"}", alice).status()).isEqualTo(201);
        assertThat(jdbc.queryForObject("select count(*) from messages where conversation_id = ?::uuid and content = ?",
                Integer.class, id, SENTINEL + " retry")).isEqualTo(1);

        // Keyset paging, newest page first, chronological within a page, no gaps or duplicates even when new
        // messages arrive between pages.
        List<String> collected = new ArrayList<>();
        Reply page = send("GET", "/api/v1/conversations/" + id + "/messages?size=7", null, alice);
        assertThat(page.status()).isEqualTo(200);
        String firstPageNewest = page.body().at("/items/6/id").asText();
        send("POST", "/api/v1/conversations/" + id + "/chat", "{\"content\":\"" + SENTINEL + " late\"}", alice);
        while (true) {
            List<String> ids = new ArrayList<>();
            page.body().get("items").forEach(item -> ids.add(item.get("id").asText()));
            collected.addAll(0, ids);
            if (!page.body().get("hasMore").asBoolean()) {
                break;
            }
            page = send("GET", "/api/v1/conversations/" + id + "/messages?size=7&before=" + ids.get(0), null, alice);
            assertThat(page.status()).isEqualTo(200);
        }
        assertThat(collected).hasSize(32);
        Set<String> unique = new HashSet<>(collected);
        assertThat(unique).hasSize(32);
        List<String> expected = jdbc.queryForList("select id::text from messages where conversation_id = ?::uuid "
                + "order by created_at, id", String.class, id).subList(0, 32);
        assertThat(collected).isEqualTo(expected);
        assertThat(collected.get(31)).isEqualTo(firstPageNewest);

        // Bad paging params, foreign cursor.
        assertThat(send("GET", "/api/v1/conversations/" + id + "/messages?size=0", null, alice).status())
                .isEqualTo(400);
        assertThat(send("GET", "/api/v1/conversations/" + id + "/messages?before=" + UUID.randomUUID(), null, alice)
                .status()).isEqualTo(400);

        // Bob: identical 404 for foreign and unknown ids, no rows change; no token: 401.
        int before = count(id);
        Reply foreignGet = send("GET", "/api/v1/conversations/" + id + "/messages", null, bob);
        Reply unknownGet = send("GET", "/api/v1/conversations/" + UUID.randomUUID() + "/messages", null, bob);
        Reply foreignPost = send("POST", "/api/v1/conversations/" + id + "/chat", "{\"content\":\"x\"}", bob);
        Reply unknownPost = send("POST", "/api/v1/conversations/" + UUID.randomUUID() + "/chat",
                "{\"content\":\"x\"}", bob);
        for (Reply r : List.of(foreignGet, unknownGet, foreignPost, unknownPost)) {
            assertThat(r.status()).isEqualTo(404);
            assertThat(r.body().get("code").asText()).isEqualTo("CONVERSATION_NOT_FOUND");
            assertThat(r.body().get("message").asText()).isEqualTo(foreignGet.body().get("message").asText());
        }
        assertThat(count(id)).isEqualTo(before);
        assertThat(send("GET", "/api/v1/conversations/" + id + "/messages", null, null).status()).isEqualTo(401);

        // Deleting the conversation deletes its messages.
        assertThat(send("DELETE", "/api/v1/conversations/" + id, null, alice).status()).isEqualTo(204);
        assertThat(count(id)).isZero();

        // Logs: positive presence and the sentinels never appear.
        String logs = output.getAll();
        assertThat(logs).contains("visible-marker").contains("Chat stored for conversation " + id)
                .contains("insert into messages");
        assertThat(logs).doesNotContain(SENTINEL).doesNotContain(REPLY_SENTINEL).doesNotContain(KEY);
    }

    @Test
    void deletingTheUserCascadesToMessages() throws Exception {
        when(aiProvider.chat(anyString(), any())).thenReturn("ok");
        String carol = register("carol");
        String id = send("POST", "/api/v1/conversations", null, carol).body().get("id").asText();
        send("POST", "/api/v1/conversations/" + id + "/chat", "{\"content\":\"hello\"}", carol);
        assertThat(count(id)).isEqualTo(2);
        jdbc.update("delete from users where id = (select user_id from conversations where id = ?::uuid)",
                UUID.fromString(id));
        assertThat(count(id)).isZero();
    }
}

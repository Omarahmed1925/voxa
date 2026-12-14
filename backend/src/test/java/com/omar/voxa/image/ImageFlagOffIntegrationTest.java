package com.omar.voxa.image;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.reset;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.support.SseTestClient;
import com.omar.voxa.support.TestConsent;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.UUID;
import java.util.function.Consumer;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

/**
 * The default: IMAGE_GENERATION_ENABLED=false (spec 007 AC1, AC8, AC10). Its own Spring context on purpose: a
 * context shared with {@code ChatFlowIntegrationTest} would be reused after other contexts reset the log levels,
 * and that test asserts on DEBUG SQL lines.
 */
@TestPropertySource(properties = "voxa.gemini.api-key=SENTINEL-KEY-0c3e")
class ImageFlagOffIntegrationTest extends PostgresIntegrationTestBase {

    @LocalServerPort
    private int port;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private ObjectMapper objectMapper;

    @MockitoBean
    private AiProvider aiProvider;

    private final HttpClient http = HttpClient.newHttpClient();

    private record Reply(int status, JsonNode body, HttpResponse<String> raw) {
    }

    private Reply send(String method, String path, String json, String token) throws Exception {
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
        return new Reply(response.statusCode(), response.body().isEmpty() ? null : objectMapper.readTree(
                response.body()), response);
    }

    @Test
    void imagesAreOffButTextAndExistingImagesStillWork() throws Exception {
        reset(aiProvider);
        when(aiProvider.chat(anyString(), any())).thenReturn("text only");
        when(aiProvider.stream(anyString(), any(), any())).thenAnswer(invocation -> {
            invocation.<Consumer<String>>getArgument(2).accept("text only");
            return "text only";
        });
        String email = "flagoff-" + UUID.randomUUID() + "@example.com";
        String token = send("POST", "/api/v1/auth/register", "{\"email\":\"" + email
                + "\",\"password\":\"flag-off-pass-7\",\"displayName\":\"Fo\"}", null).body().get("accessToken")
                .asText();
        TestConsent.grant(port, token);
        String id = send("POST", "/api/v1/conversations", null, token).body().get("id").asText();

        assertThat(send("GET", "/api/v1/me/usage", null, token).body().get("imageGenerationEnabled").asBoolean())
                .isFalse();

        // An unknown conversation is still 404 first.
        Reply unknown = send("POST", "/api/v1/conversations/" + UUID.randomUUID() + "/image", "{\"prompt\":\"x\"}",
                token);
        assertThat(unknown.status()).isEqualTo(404);
        assertThat(unknown.body().get("code").asText()).isEqualTo("CONVERSATION_NOT_FOUND");

        // Own conversation: 503 without Retry-After, nothing written, no AI call.
        Reply disabled = send("POST", "/api/v1/conversations/" + id + "/image", "{\"prompt\":\"a fox\"}", token);
        assertThat(disabled.status()).isEqualTo(503);
        assertThat(disabled.body().get("code").asText()).isEqualTo("IMAGE_GENERATION_DISABLED");
        assertThat(disabled.body().get("message").asText()).isEqualTo("Image generation isn't available right now.");
        assertThat(disabled.raw().headers().firstValue("Retry-After")).isEmpty();
        verify(aiProvider, never()).generateImage(anyString());

        // /assist is /chat: text, 201, no classification call; the stream variant too.
        Reply assisted = send("POST", "/api/v1/conversations/" + id + "/assist", "{\"content\":\"draw a fox\"}",
                token);
        assertThat(assisted.status()).isEqualTo(201);
        assertThat(assisted.body().at("/assistantMessage/type").asText()).isEqualTo("TEXT");
        assertThat(assisted.body().at("/assistantMessage/content").asText()).isEqualTo("text only");
        SseTestClient.Reply streamed = new SseTestClient(port).post("/api/v1/conversations/" + id + "/assist/stream",
                "{\"content\":\"draw a fox\"}", token);
        assertThat(streamed.names()).containsExactly("delta", "done");
        verify(aiProvider, never()).classifyIntent(anyString(), anyString());
        verify(aiProvider, never()).generateImage(anyString());

        // The Gallery list works (empty here, not an error).
        Reply gallery = send("GET", "/api/v1/images", null, token);
        assertThat(gallery.status()).isEqualTo(200);
        assertThat(gallery.body().get("items")).isEmpty();
        assertThat(gallery.body().get("hasMore").asBoolean()).isFalse();
        assertThat(jdbc.queryForObject("select count(*) from messages where conversation_id = ?::uuid", Integer.class,
                id)).isEqualTo(4);
    }
}

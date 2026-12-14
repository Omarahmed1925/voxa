package com.omar.voxa.image;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doReturn;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.reset;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.ai.AiMessage;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.AiProviderBusyException;
import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.ai.GeneratedImage;
import com.omar.voxa.support.SseTestClient;
import com.omar.voxa.support.TestConsent;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpHeaders;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.TreeMap;
import java.util.UUID;
import java.util.function.Consumer;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

/**
 * Stage 7 end to end with the flag on: real HTTP, Postgres and the local-disk storage in a temp directory, a mocked
 * {@link AiProvider} (never Gemini). /image, serving with its headers and the identical 404, the Gallery list and
 * paging, /assist (JSON and streamed) routing, failures storing nothing, validation, image context, and the conversation
 * delete removing rows and files.
 */
@TestPropertySource(properties = {
        "voxa.image-generation-enabled=true",
        "voxa.chat.stream.heartbeat=PT0.2S"})
class ImageFlowIntegrationTest extends PostgresIntegrationTestBase {

    static final byte[] PNG = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n', 0, 0, 0, 13, 'I', 'H', 'D', 'R'};
    private static final String PASSWORD = "image-flow-pass-7";
    private static final Path UPLOADS;

    static {
        try {
            UPLOADS = Files.createTempDirectory("voxa-uploads-");
        } catch (IOException ex) {
            throw new UncheckedIOException(ex);
        }
    }

    @DynamicPropertySource
    static void uploads(DynamicPropertyRegistry registry) {
        registry.add("voxa.storage.uploads-dir", UPLOADS::toString);
    }

    @LocalServerPort
    private int port;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private ObjectMapper objectMapper;

    @MockitoBean
    private AiProvider aiProvider;

    private final HttpClient http = HttpClient.newHttpClient();

    private record Reply(int status, JsonNode body, byte[] bytes, HttpHeaders headers) {
    }

    @BeforeEach
    void stubs() {
        reset(aiProvider);
        when(aiProvider.generateImage(anyString())).thenReturn(new GeneratedImage(PNG, "image/png"));
        when(aiProvider.classifyIntent(anyString(), anyString())).thenAnswer(invocation ->
                invocation.<String>getArgument(1).contains("draw") ? "IMAGE" : "TEXT");
        when(aiProvider.chat(anyString(), any())).thenReturn("A text answer");
        when(aiProvider.stream(anyString(), any(), any())).thenAnswer(invocation -> {
            Consumer<String> onDelta = invocation.getArgument(2);
            onDelta.accept("A streamed ");
            onDelta.accept("answer");
            return "A streamed answer";
        });
    }

    private Reply send(String method, String path, String json, String token, Map<String, String> headers)
            throws IOException, InterruptedException {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                .method(method, json == null ? HttpRequest.BodyPublishers.noBody()
                        : HttpRequest.BodyPublishers.ofString(json));
        if (json != null) {
            request.header("Content-Type", "application/json");
        }
        if (token != null) {
            request.header("Authorization", "Bearer " + token);
        }
        headers.forEach(request::header);
        HttpResponse<byte[]> response = http.send(request.build(), HttpResponse.BodyHandlers.ofByteArray());
        JsonNode body = null;
        String type = response.headers().firstValue("Content-Type").orElse("");
        if (type.startsWith("application/json") && response.body().length > 0) {
            body = objectMapper.readTree(response.body());
        }
        return new Reply(response.statusCode(), body, response.body(), response.headers());
    }

    private Reply send(String method, String path, String json, String token) throws Exception {
        return send(method, path, json, token, Map.of());
    }

    private String register(String name) throws Exception {
        String email = name + "-" + UUID.randomUUID() + "@example.com";
        return TestConsent.grant(port, send("POST", "/api/v1/auth/register", "{\"email\":\"" + email
                + "\",\"password\":\"" + PASSWORD + "\",\"displayName\":\"" + name + "\"}", null).body()
                .get("accessToken").asText());
    }

    private String conversation(String token) throws Exception {
        return send("POST", "/api/v1/conversations", null, token).body().get("id").asText();
    }

    private int images(String conversationId) {
        return jdbc.queryForObject("select count(*) from images where conversation_id = ?::uuid", Integer.class,
                conversationId);
    }

    private int messages(String conversationId) {
        return jdbc.queryForObject("select count(*) from messages where conversation_id = ?::uuid", Integer.class,
                conversationId);
    }

    private long files() throws IOException {
        try (var list = Files.list(UPLOADS)) {
            return list.count();
        }
    }

    /** Everything but the per-response values (Date, and Content-Length, which follows the timestamp's digits). */
    private static Map<String, List<String>> stableHeaders(HttpHeaders headers) {
        Map<String, List<String>> map = new TreeMap<>(headers.map());
        map.keySet().removeIf(name -> name.equalsIgnoreCase("date") || name.equalsIgnoreCase("content-length"));
        return map;
    }

    @Test
    void imageTurnIsStoredServedListedAndDeletedWithItsConversation() throws Exception {
        String alice = register("alice");
        String bob = register("bob");
        String id = conversation(alice);
        long filesBefore = files();

        Reply created = send("POST", "/api/v1/conversations/" + id + "/image", "{\"prompt\":\"  a red fox \"}", alice);
        assertThat(created.status()).isEqualTo(201);
        assertThat(created.body().at("/userMessage/type").asText()).isEqualTo("TEXT");
        assertThat(created.body().at("/userMessage/imageUrl").isNull()).isTrue();
        assertThat(created.body().at("/assistantMessage/type").asText()).isEqualTo("IMAGE");
        assertThat(created.body().at("/assistantMessage/content").asText()).isEqualTo("a red fox");
        assertThat(created.body().at("/conversation/title").asText()).isEqualTo("a red fox");
        String url = created.body().at("/assistantMessage/imageUrl").asText();
        assertThat(url).matches("/api/v1/images/[0-9a-f-]{36}");
        String imageId = url.substring(url.lastIndexOf('/') + 1);
        assertThat(images(id)).isEqualTo(1);
        assertThat(messages(id)).isEqualTo(2);
        assertThat(files()).isEqualTo(filesBefore + 1);
        assertThat(jdbc.queryForMap("select mime_type, byte_size, storage_key from images where id = ?::uuid",
                imageId)).containsEntry("mime_type", "image/png").containsEntry("byte_size", PNG.length)
                .containsEntry("storage_key", imageId + ".png");
        assertThat(Files.readAllBytes(UPLOADS.resolve(imageId + ".png"))).isEqualTo(PNG);

        // Served to the owner with the stored type, nosniff, a private immutable cache and an ETag.
        Reply served = send("GET", url, null, alice);
        assertThat(served.status()).isEqualTo(200);
        assertThat(served.bytes()).isEqualTo(PNG);
        assertThat(served.headers().firstValue("Content-Type")).hasValue("image/png");
        assertThat(served.headers().allValues("X-Content-Type-Options")).containsExactly("nosniff");
        assertThat(served.headers().allValues("Cache-Control"))
                .containsExactly("private, max-age=31536000, immutable");
        assertThat(served.headers().firstValue("ETag")).hasValue("\"" + imageId + "\"");
        assertThat(send("GET", url, null, alice, Map.of("If-None-Match", "\"" + imageId + "\"")).status())
                .isEqualTo(304);

        // The message list exposes type and imageUrl.
        JsonNode page = send("GET", "/api/v1/conversations/" + id + "/messages", null, alice).body();
        assertThat(page.at("/items/1/type").asText()).isEqualTo("IMAGE");
        assertThat(page.at("/items/1/imageUrl").asText()).isEqualTo(url);
        assertThat(page.at("/items/0/imageUrl").isNull()).isTrue();

        // A later chat turn sends the image as its prompt text, never bytes or the URL.
        send("POST", "/api/v1/conversations/" + id + "/chat", "{\"content\":\"make it blue\"}", alice);
        @SuppressWarnings("unchecked")
        ArgumentCaptor<List<AiMessage>> history = ArgumentCaptor.forClass(List.class);
        verify(aiProvider).chat(anyString(), history.capture());
        assertThat(history.getValue()).extracting(AiMessage::text)
                .containsExactly("a red fox", "[image: a red fox]", "make it blue");

        // A second image whose file goes missing.
        String second = send("POST", "/api/v1/conversations/" + id + "/image", "{\"prompt\":\"a boat\"}", alice)
                .body().at("/assistantMessage/imageUrl").asText();
        Files.delete(UPLOADS.resolve(second.substring(second.lastIndexOf('/') + 1) + ".png"));

        // Identical 404 for a foreign, unknown, malformed and file-missing id; 401 without a token.
        Reply foreign = send("GET", url, null, bob);
        List<Reply> notFound = List.of(foreign, send("GET", "/api/v1/images/" + UUID.randomUUID(), null, alice),
                send("GET", "/api/v1/images/not-a-uuid", null, alice), send("GET", "/api/v1/images/123", null, alice),
                send("GET", second, null, alice));
        for (Reply reply : notFound) {
            assertThat(reply.status()).isEqualTo(404);
            assertThat(reply.body().get("code").asText()).isEqualTo("IMAGE_NOT_FOUND");
            assertThat(reply.body().get("message").asText()).isEqualTo(foreign.body().get("message").asText());
            assertThat(stableHeaders(reply.headers())).isEqualTo(stableHeaders(foreign.headers()));
        }
        assertThat(send("GET", url, null, null).status()).isEqualTo(401);

        // Gallery: only the caller's, newest first, keyset paged; a foreign cursor is 400; size is checked.
        JsonNode gallery = send("GET", "/api/v1/images", null, alice).body();
        assertThat(gallery.get("items")).hasSize(2);
        assertThat(gallery.at("/items/0/url").asText()).isEqualTo(second);
        assertThat(gallery.at("/items/1/prompt").asText()).isEqualTo("a red fox");
        assertThat(gallery.at("/items/1/conversationId").asText()).isEqualTo(id);
        JsonNode first = send("GET", "/api/v1/images?size=1", null, alice).body();
        assertThat(first.get("hasMore").asBoolean()).isTrue();
        JsonNode rest = send("GET", "/api/v1/images?size=1&before=" + first.at("/items/0/id").asText(), null, alice)
                .body();
        assertThat(rest.at("/items/0/id").asText()).isEqualTo(imageId);
        assertThat(rest.get("hasMore").asBoolean()).isFalse();
        assertThat(send("GET", "/api/v1/images", null, bob).body().get("items")).isEmpty();
        Reply foreignCursor = send("GET", "/api/v1/images?before=" + imageId, null, bob);
        assertThat(foreignCursor.status()).isEqualTo(400);
        assertThat(foreignCursor.body().get("code").asText()).isEqualTo("VALIDATION_ERROR");
        assertThat(send("GET", "/api/v1/images?size=51", null, alice).status()).isEqualTo(400);

        // Bob cannot create images in Alice's conversation.
        Reply foreignPost = send("POST", "/api/v1/conversations/" + id + "/image", "{\"prompt\":\"x\"}", bob);
        assertThat(foreignPost.status()).isEqualTo(404);
        assertThat(foreignPost.body().get("code").asText()).isEqualTo("CONVERSATION_NOT_FOUND");

        // Deleting the conversation removes its rows and files.
        long filesWithConversation = files();
        assertThat(send("DELETE", "/api/v1/conversations/" + id, null, alice).status()).isEqualTo(204);
        assertThat(images(id)).isZero();
        assertThat(files()).isEqualTo(filesWithConversation - 1);
        assertThat(send("GET", url, null, alice).status()).isEqualTo(404);
    }

    @Test
    void failuresAndInvalidPayloadsStoreNothing() throws Exception {
        String carol = register("carol");
        String id = conversation(carol);
        long filesBefore = files();
        String path = "/api/v1/conversations/" + id + "/image";

        doThrow(new AiProviderErrorException("finish_image_safety")).when(aiProvider).generateImage(anyString());
        Reply blocked = send("POST", path, "{\"prompt\":\"blocked\"}", carol);
        assertThat(blocked.status()).isEqualTo(502);
        assertThat(blocked.body().get("code").asText()).isEqualTo("AI_PROVIDER_ERROR");
        assertThat(new String(blocked.bytes(), StandardCharsets.UTF_8)).doesNotContain("blocked\"").doesNotContain(
                "safety");

        doThrow(new AiProviderBusyException(Duration.ofSeconds(7))).when(aiProvider).generateImage(anyString());
        Reply busy = send("POST", path, "{\"prompt\":\"busy\"}", carol);
        assertThat(busy.status()).isEqualTo(503);
        assertThat(busy.body().get("code").asText()).isEqualTo("AI_PROVIDER_BUSY");
        assertThat(busy.headers().firstValue("Retry-After")).hasValue("7");

        for (byte[] payload : new byte[][] {new byte[0], "<svg xmlns='http://www.w3.org/2000/svg'/>".getBytes(),
                "<html><body>".getBytes()}) {
            doReturn(new GeneratedImage(payload, "image/png")).when(aiProvider).generateImage(anyString());
            Reply invalid = send("POST", path, "{\"prompt\":\"bad payload\"}", carol);
            assertThat(invalid.status()).isEqualTo(502);
            assertThat(invalid.body().get("code").asText()).isEqualTo("AI_PROVIDER_ERROR");
        }

        // Prompt validation matches chat.
        assertThat(send("POST", path, "{\"prompt\":\"   \"}", carol).status()).isEqualTo(400);
        assertThat(send("POST", path, "{\"prompt\":\"bell\\u0007\"}", carol).status()).isEqualTo(400);
        assertThat(send("POST", path, "{\"prompt\":\"" + "a".repeat(4001) + "\"}", carol).status()).isEqualTo(400);
        assertThat(send("POST", path, "{\"prompt\":\"" + "\uD83D\uDE00".repeat(4000) + "\"}", carol).status())
                .isEqualTo(502);

        assertThat(messages(id)).isZero();
        assertThat(images(id)).isZero();
        assertThat(files()).isEqualTo(filesBefore);
    }

    @Test
    void assistRoutesByIntentAndStreamsImageTurns() throws Exception {
        String dave = register("dave");
        String id = conversation(dave);

        Reply image = send("POST", "/api/v1/conversations/" + id + "/assist", "{\"content\":\"draw a lighthouse\"}",
                dave);
        assertThat(image.status()).isEqualTo(201);
        assertThat(image.body().at("/assistantMessage/type").asText()).isEqualTo("IMAGE");
        Reply text = send("POST", "/api/v1/conversations/" + id + "/assist", "{\"content\":\"how tall is it\"}", dave);
        assertThat(text.status()).isEqualTo(201);
        assertThat(text.body().at("/assistantMessage/type").asText()).isEqualTo("TEXT");
        assertThat(text.body().at("/assistantMessage/content").asText()).isEqualTo("A text answer");
        // The classification text is never returned.
        assertThat(new String(text.bytes(), StandardCharsets.UTF_8)).doesNotContain("\"TEXT\",\"content\":\"TEXT");

        SseTestClient sse = new SseTestClient(port);
        SseTestClient.Reply streamedImage = sse.post("/api/v1/conversations/" + id + "/assist/stream",
                "{\"content\":\"draw a tree\"}", dave);
        assertThat(streamedImage.status()).isEqualTo(200);
        assertThat(streamedImage.names()).containsExactly("pending", "done");
        assertThat(objectMapper.readTree(streamedImage.events().get(0).data()).get("type").asText()).isEqualTo("IMAGE");
        assertThat(objectMapper.readTree(streamedImage.last().data()).at("/assistantMessage/type").asText())
                .isEqualTo("IMAGE");

        SseTestClient.Reply streamedText = sse.post("/api/v1/conversations/" + id + "/assist/stream",
                "{\"content\":\"and why\"}", dave);
        assertThat(streamedText.names()).containsExactly("delta", "delta", "done");

        doThrow(new AiProviderErrorException("no_image")).when(aiProvider).generateImage(anyString());
        SseTestClient.Reply failed = sse.post("/api/v1/conversations/" + id + "/assist/stream",
                "{\"content\":\"draw a cloud\"}", dave);
        assertThat(failed.names()).containsExactly("pending", "error");
        assertThat(objectMapper.readTree(failed.last().data()).get("code").asText()).isEqualTo("AI_PROVIDER_ERROR");
        Reply jsonFailed = send("POST", "/api/v1/conversations/" + id + "/assist", "{\"content\":\"draw a hill\"}",
                dave);
        assertThat(jsonFailed.status()).isEqualTo(502);

        assertThat(messages(id)).isEqualTo(8);
        assertThat(images(id)).isEqualTo(2);
        assertThat(send("GET", "/api/v1/me/usage", null, dave).body().get("imageGenerationEnabled").asBoolean())
                .isTrue();
        assertThat(send("GET", "/api/v1/me/usage", null, null).status()).isEqualTo(401);
    }
}

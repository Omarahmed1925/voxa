package com.omar.voxa.image;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.support.SseTestClient;
import com.omar.voxa.support.TestConsent;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.net.InetSocketAddress;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.Base64;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CopyOnWriteArrayList;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;

/**
 * Spec 007 AC18, real stack: the REAL {@code GeminiProvider} (image, classification and chat calls) against a local
 * stub (never Google), Postgres, the local-disk storage, Tomcat and a real HTTP client, with {@code org.*} (Spring,
 * Tomcat, Hibernate) and the app at TRACE. Across /image, /assist (image and text, JSON and streamed), serving the
 * bytes, a 5xx -> retry -> safety block, a rejected SVG payload and the conversation delete, no prompt, reply, base64
 * or image bytes, bearer token or API key may appear in any log line or error body.
 * {@link #negativeControlTheCheckCatchesALeak} proves the capture would see a leak.
 */
@ExtendWith(OutputCaptureExtension.class)
@DirtiesContext
@TestPropertySource(properties = {
        "logging.level.root=INFO",
        "logging.level.org=TRACE",
        "logging.level.org.springframework=TRACE",
        "logging.level.org.apache=TRACE",
        "logging.level.org.hibernate=TRACE",
        "logging.level.org.testcontainers=INFO",
        "logging.level.org.springframework.test=INFO",
        "logging.level.org.springframework.boot.test=INFO",
        "logging.level.com.omar.voxa=TRACE",
        "voxa.image-generation-enabled=true",
        "voxa.gemini.api-key=" + ImageLoggingIntegrationTest.KEY,
        "voxa.gemini.chat-model=chat-model",
        "voxa.gemini.image-model=image-model",
        "voxa.gemini.intent-model=intent-model",
        "voxa.gemini.retry-backoff=PT0.01S",
        "voxa.chat.stream.heartbeat=PT0.2S"})
class ImageLoggingIntegrationTest extends PostgresIntegrationTestBase {

    static final String KEY = "SENTINEL-KEY-4be2";
    private static final String PROMPT = "SENTINEL-PROMPT-c81d";
    private static final String REPLY = "SENTINEL-REPLY-a3f0";
    private static final String PASSWORD = "image-log-pass-7";
    /** A PNG whose base64 is long and unique enough to search for. */
    private static final byte[] PNG = png();
    private static final String PNG_BASE64 = Base64.getEncoder().encodeToString(PNG);

    private record Canned(int status, String body) {
    }

    private static final ConcurrentLinkedQueue<Canned> IMAGE = new ConcurrentLinkedQueue<>();
    private static final ConcurrentLinkedQueue<Canned> INTENT = new ConcurrentLinkedQueue<>();
    private static final ConcurrentLinkedQueue<Canned> CHAT = new ConcurrentLinkedQueue<>();
    private static final List<String> SEEN = new CopyOnWriteArrayList<>();
    private static final HttpServer STUB;
    private static final Path UPLOADS;

    static {
        try {
            STUB = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
            UPLOADS = Files.createTempDirectory("voxa-log-uploads-");
        } catch (IOException ex) {
            throw new UncheckedIOException(ex);
        }
        STUB.createContext("/", ImageLoggingIntegrationTest::answer);
        STUB.start();
    }

    private static byte[] png() {
        byte[] bytes = new byte[600];
        byte[] signature = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n'};
        System.arraycopy(signature, 0, bytes, 0, signature.length);
        for (int i = 8; i < bytes.length; i++) {
            bytes[i] = (byte) (i * 31 + 7);
        }
        return bytes;
    }

    private static void answer(HttpExchange exchange) throws IOException {
        exchange.getRequestBody().readAllBytes();
        String path = exchange.getRequestURI().getPath();
        SEEN.add(path + " " + exchange.getRequestHeaders().getFirst("x-goog-api-key"));
        ConcurrentLinkedQueue<Canned> queue = path.contains("image-model") ? IMAGE
                : path.contains("intent-model") ? INTENT : CHAT;
        Canned canned = queue.poll();
        if (canned == null) {
            canned = new Canned(500, "{}");
        }
        byte[] bytes = canned.body().getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().add("Content-Type", "application/json");
        exchange.sendResponseHeaders(canned.status(), bytes.length);
        exchange.getResponseBody().write(bytes);
        exchange.close();
    }

    @DynamicPropertySource
    static void stub(DynamicPropertyRegistry registry) {
        registry.add("voxa.gemini.base-url", () -> "http://127.0.0.1:" + STUB.getAddress().getPort());
        registry.add("voxa.storage.uploads-dir", UPLOADS::toString);
    }

    @AfterAll
    static void stopStub() {
        STUB.stop(0);
    }

    @BeforeEach
    void clear() {
        IMAGE.clear();
        INTENT.clear();
        CHAT.clear();
        SEEN.clear();
    }

    @LocalServerPort
    private int port;

    @Autowired
    private ObjectMapper objectMapper;

    private final HttpClient http = HttpClient.newHttpClient();

    private record Reply(int status, String body) {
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
        HttpResponse<byte[]> response = http.send(request.build(), HttpResponse.BodyHandlers.ofByteArray());
        return new Reply(response.statusCode(), new String(response.body(), StandardCharsets.ISO_8859_1));
    }

    private JsonNode json(Reply reply) throws IOException {
        return objectMapper.readTree(reply.body());
    }

    private static Canned image(String base64) {
        return new Canned(200, "{\"candidates\":[{\"content\":{\"role\":\"model\",\"parts\":[{\"text\":\"" + REPLY
                + "\"},{\"inlineData\":{\"mimeType\":\"image/png\",\"data\":\"" + base64
                + "\"}}]},\"finishReason\":\"STOP\",\"index\":0}]}");
    }

    private static Canned text(String text) {
        return new Canned(200, "{\"candidates\":[{\"content\":{\"role\":\"model\",\"parts\":[{\"text\":\"" + text
                + "\"}]},\"finishReason\":\"STOP\",\"index\":0}]}");
    }

    private static Canned intent(String label) {
        return text("{\\\"intent\\\":\\\"" + label + "\\\"}");
    }

    private static void assertNoSecrets(String logs, String token) {
        assertThat(logs).doesNotContain(PROMPT).doesNotContain(REPLY).doesNotContain(KEY).doesNotContain(token)
                .doesNotContain(PNG_BASE64.substring(0, 40)).doesNotContain(PNG_BASE64.substring(200, 240));
    }

    private String register() throws Exception {
        return TestConsent.grant(port, json(send("POST", "/api/v1/auth/register", "{\"email\":\"ilog-"
                + UUID.randomUUID() + "@example.com\",\"password\":\"" + PASSWORD + "\",\"displayName\":\"Il\"}",
                null)).get("accessToken").asText());
    }

    @Test
    void imagePathsNeverLogPromptsBytesTokensOrTheKey(CapturedOutput output) throws Exception {
        String token = register();
        String id = json(send("POST", "/api/v1/conversations", null, token)).get("id").asText();
        String base = "/api/v1/conversations/" + id;

        // 1. /image succeeds; the bytes are served.
        IMAGE.add(image(PNG_BASE64));
        Reply created = send("POST", base + "/image", "{\"prompt\":\"" + PROMPT + " one\"}", token);
        assertThat(created.status()).isEqualTo(201);
        Reply served = send("GET", json(created).at("/assistantMessage/imageUrl").asText(), null, token);
        assertThat(served.body().getBytes(StandardCharsets.ISO_8859_1)).isEqualTo(PNG);

        // 2. /assist: classified IMAGE, then TEXT (JSON); then IMAGE streamed.
        INTENT.add(intent("IMAGE"));
        IMAGE.add(image(PNG_BASE64));
        assertThat(json(send("POST", base + "/assist", "{\"content\":\"" + PROMPT + " draw\"}", token))
                .at("/assistantMessage/type").asText()).isEqualTo("IMAGE");
        INTENT.add(intent("TEXT"));
        CHAT.add(text(REPLY));
        assertThat(json(send("POST", base + "/assist", "{\"content\":\"" + PROMPT + " ask\"}", token))
                .at("/assistantMessage/content").asText()).isEqualTo(REPLY);
        INTENT.add(intent("IMAGE"));
        IMAGE.add(image(PNG_BASE64));
        SseTestClient.Reply streamed = new SseTestClient(port).post(base + "/assist/stream",
                "{\"content\":\"" + PROMPT + " streamed\"}", token);
        assertThat(streamed.names()).containsExactly("pending", "done");

        // 3. 5xx echoing the prompt, retried, then a safety block: 502 with the generic body.
        IMAGE.add(new Canned(500, "{\"error\":{\"code\":500,\"message\":\"failed on " + PROMPT + "\"}}"));
        IMAGE.add(new Canned(200, "{\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"" + REPLY
                + "\"}]},\"finishReason\":\"IMAGE_SAFETY\"}]}"));
        Reply blocked = send("POST", base + "/image", "{\"prompt\":\"" + PROMPT + " two\"}", token);
        assertThat(blocked.status()).isEqualTo(502);
        assertThat(blocked.body()).doesNotContain(PROMPT).doesNotContain(REPLY);

        // 4. A payload that is not an image (an SVG that echoes the prompt): rejected, nothing stored.
        IMAGE.add(image(Base64.getEncoder().encodeToString(("<svg><text>" + PROMPT + "</text></svg>")
                .getBytes(StandardCharsets.UTF_8))));
        Reply svg = send("POST", base + "/image", "{\"prompt\":\"" + PROMPT + " three\"}", token);
        assertThat(svg.status()).isEqualTo(502);
        assertThat(svg.body()).doesNotContain(PROMPT);

        // 5. The delete removes the three files.
        assertThat(send("DELETE", base, null, token).status()).isEqualTo(204);
        try (var files = Files.list(UPLOADS)) {
            assertThat(files).isEmpty();
        }

        assertThat(SEEN).hasSize(10).allSatisfy(line -> assertThat(line).endsWith(" " + KEY));
        String logs = output.getAll();
        // Non-vacuous: the raised loggers wrote, through the real provider, Tomcat and Hibernate.
        assertThat(logs).contains("insert into images")
                .contains("AI image for conversation " + id)
                .contains("Assist for conversation " + id + ": IMAGE")
                .contains("Assist stream for conversation " + id + ": IMAGE")
                .contains("Gemini image attempt 1 failed (http_500)")
                .contains("AI provider error: finish_image_safety")
                .contains("AI provider error: image_type_rejected")
                .contains("Removed 3 image files of deleted conversation " + id)
                .contains("o.a.")
                .contains("o.h.");
        assertNoSecrets(logs, token);
    }

    @Test
    void negativeControlTheCheckCatchesALeak(CapturedOutput output) throws Exception {
        String token = register();
        LoggerFactory.getLogger("org.hibernate.SQL").debug("leak {}", PROMPT);
        LoggerFactory.getLogger("org.apache.catalina.core.ContainerBase").trace("leak {}", PNG_BASE64);
        LoggerFactory.getLogger("org.springframework.web.client.RestClient").info("leak Bearer {}", token);
        String logs = output.getAll();
        assertThat(logs).contains(PROMPT).contains(PNG_BASE64).contains(token);
        assertThatThrownBy(() -> assertNoSecrets(logs, token)).isInstanceOf(AssertionError.class);
    }
}

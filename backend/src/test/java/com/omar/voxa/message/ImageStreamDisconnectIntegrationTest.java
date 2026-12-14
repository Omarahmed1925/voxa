package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.reset;
import static org.mockito.Mockito.times;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.GeneratedImage;
import com.omar.voxa.support.SseTestClient;
import com.omar.voxa.support.TestConsent;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.UUID;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

/**
 * Spec 007 AC28 end to end over real HTTP: a paid image is stored once even when the client leaves, or the deadline
 * passes, while the provider is still generating it; a retry with the same clientMessageId replays it without a second
 * provider call. The provider blocks on a latch. Text deadline 1 s, image deadline 2 s, heartbeat 0.2 s.
 */
@TestPropertySource(properties = {
        "voxa.image-generation-enabled=true",
        "voxa.chat.stream.deadline=PT1S",
        "voxa.chat.stream.image-deadline=PT2S",
        "voxa.chat.stream.heartbeat=PT0.2S"})
class ImageStreamDisconnectIntegrationTest extends PostgresIntegrationTestBase {

    private static final byte[] PNG = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n', 0, 0, 0, 13, 'I', 'H',
        'D', 'R'};
    private static final String PASSWORD = "image-gone-pass-7";
    private static final Path UPLOADS;

    static {
        try {
            UPLOADS = Files.createTempDirectory("voxa-uploads-gone-");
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

    @Autowired
    private ChatStreamWorkers workers;

    @MockitoBean
    private AiProvider aiProvider;

    private final HttpClient http = HttpClient.newHttpClient();
    private final CountDownLatch generating = new CountDownLatch(1);
    private final CountDownLatch release = new CountDownLatch(1);
    private SseTestClient sse;

    @BeforeEach
    void setUp() {
        sse = new SseTestClient(port);
        reset(aiProvider);
        when(aiProvider.classifyIntent(anyString(), anyString())).thenReturn("IMAGE");
        when(aiProvider.generateImage(anyString())).thenAnswer(invocation -> {
            generating.countDown();
            // An interrupt here would be the bug: the paid call cancelled by a disconnect or the deadline.
            try {
                if (!release.await(10, TimeUnit.SECONDS)) {
                    throw new IllegalStateException("never released");
                }
            } catch (InterruptedException ex) {
                throw new IllegalStateException("the paid image call was interrupted", ex);
            }
            return new GeneratedImage(PNG, "image/png");
        });
    }

    @AfterEach
    void releaseBlockedWork() {
        release.countDown();
        await().atMost(Duration.ofSeconds(5)).until(() -> workers.active() == 0 && workers.activePaid() == 0);
    }

    private String register(String name) throws Exception {
        String email = name + "-" + UUID.randomUUID() + "@example.com";
        return TestConsent.grant(port, json(post("/api/v1/auth/register", "{\"email\":\"" + email
                + "\",\"password\":\"" + PASSWORD + "\",\"displayName\":\"" + name + "\"}", null))
                .get("accessToken").asText());
    }

    private String conversation(String token) throws Exception {
        return json(post("/api/v1/conversations", null, token)).get("id").asText();
    }

    private String post(String path, String body, String token) throws Exception {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                .POST(body == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(body))
                .header("Content-Type", "application/json");
        if (token != null) {
            request.header("Authorization", "Bearer " + token);
        }
        return http.send(request.build(), HttpResponse.BodyHandlers.ofString()).body();
    }

    private JsonNode json(String body) throws IOException {
        return objectMapper.readTree(body);
    }

    private int count(String table, String conversationId) {
        return jdbc.queryForObject("select count(*) from " + table + " where conversation_id = ?::uuid",
                Integer.class, conversationId);
    }

    private long files() throws IOException {
        try (var list = Files.list(UPLOADS)) {
            return list.count();
        }
    }

    private static String path(String id) {
        return "/api/v1/conversations/" + id + "/assist/stream";
    }

    private static String body(UUID clientMessageId) {
        return "{\"content\":\"draw a lighthouse\",\"clientMessageId\":\"" + clientMessageId + "\"}";
    }

    /** The retry the app sends on return: one {@code done} with the stored IMAGE message, no provider call. */
    private void assertReplayed(String token, String id, UUID clientMessageId) throws Exception {
        SseTestClient.Reply replay = sse.post(path(id), body(clientMessageId), token);
        assertThat(replay.names()).containsExactly("done");
        JsonNode done = json(replay.last().data());
        assertThat(done.at("/assistantMessage/type").asText()).isEqualTo("IMAGE");
        assertThat(done.at("/assistantMessage/imageUrl").asText()).startsWith("/api/v1/images/");
        verify(aiProvider, times(1)).generateImage(anyString());
    }

    @Test
    void clientDisconnectDuringGenerationStillStoresTheImageOnceAndARetryReplaysIt() throws Exception {
        String token = register("gone");
        String id = conversation(token);
        UUID clientMessageId = UUID.randomUUID();
        long filesBefore = files();

        String read = sse.postAndDisconnectAfter(path(id), body(clientMessageId), token, "IMAGE");
        assertThat(read).contains("event:pending");
        assertThat(generating.await(5, TimeUnit.SECONDS)).isTrue();

        // The server noticed (heartbeat write fails) and the stream thread has ended; the paid call is still running.
        await().atMost(Duration.ofSeconds(5)).until(() -> workers.active() == 0);
        assertThat(workers.activePaid()).isEqualTo(1);
        assertThat(count("images", id)).isZero();

        release.countDown();
        await().atMost(Duration.ofSeconds(5)).until(() -> count("images", id) == 1);
        assertThat(count("messages", id)).isEqualTo(2);
        assertThat(files()).isEqualTo(filesBefore + 1);

        assertReplayed(token, id, clientMessageId);
        assertThat(count("images", id)).isEqualTo(1);
        assertThat(files()).isEqualTo(filesBefore + 1);
    }

    @Test
    void imageTurnGetsTheLongerDeadlineAndADeadlineNeverDropsThePaidImage() throws Exception {
        String token = register("slow");
        String id = conversation(token);
        UUID clientMessageId = UUID.randomUUID();

        long started = System.nanoTime();
        SseTestClient.Reply reply = sse.post(path(id), body(clientMessageId), token);
        long tookMs = (System.nanoTime() - started) / 1_000_000;

        assertThat(reply.names()).containsExactly("pending", "error");
        assertThat(json(reply.last().data()).get("code").asText()).isEqualTo("AI_PROVIDER_ERROR");
        // The image deadline (2 s), not the text deadline (1 s).
        assertThat(tookMs).isBetween(1_800L, 6_000L);
        assertThat(workers.activePaid()).isEqualTo(1);

        release.countDown();
        await().atMost(Duration.ofSeconds(5)).until(() -> count("images", id) == 1);

        assertReplayed(token, id, clientMessageId);
        assertThat(count("images", id)).isEqualTo(1);
    }
}

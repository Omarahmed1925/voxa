package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.awaitility.Awaitility.await;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.support.SseTestClient;
import com.omar.voxa.support.TestConsent;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.OutputStream;
import java.io.UncheckedIOException;
import java.net.InetSocketAddress;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.atomic.AtomicBoolean;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;

/**
 * Spec 006 AC12, real stack: Tomcat on a random port, a real HTTP client, the REAL {@code GeminiProvider} over
 * WebClient / Reactor Netty against a local SSE stub (never Google), Postgres. Everything that could log runs at
 * DEBUG or TRACE: the app, {@code org.springframework} (web, codecs, WebClient), {@code org.apache} (Tomcat),
 * Hibernate, {@code reactor} and {@code io.netty}. Across a successful stream, a mid-stream provider failure and a
 * client disconnect, none of a prompt marker, a reply marker, the bearer token or the API key may appear in any log
 * line. Positive checks prove the raised loggers wrote; {@link #negativeControlTheCheckCatchesALeak} proves the
 * capture and the check would see a leak.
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
        // The test framework's own TRACE lines print this class's test properties (the stub key); not app logging.
        "logging.level.org.springframework.test=INFO",
        "logging.level.org.springframework.boot.test=INFO",
        "logging.level.reactor=TRACE",
        "logging.level.io.netty=DEBUG",
        "logging.level.com.omar.voxa=TRACE",
        "voxa.gemini.api-key=" + ChatStreamLoggingIntegrationTest.KEY,
        "voxa.gemini.chat-model=test-model",
        "voxa.gemini.retry-backoff=PT0.05S",
        "voxa.chat.stream.heartbeat=PT0.2S"})
class ChatStreamLoggingIntegrationTest extends PostgresIntegrationTestBase {

    static final String KEY = "SENTINEL-KEY-91ad";
    private static final String PROMPT = "SENTINEL-PROMPT-5c2e";
    private static final String REPLY = "SENTINEL-REPLY-0f7b";
    private static final String PASSWORD = "stream-log-pass-7";

    /** One canned upstream answer: SSE chunks written with a pause between them. */
    private record Upstream(int status, List<String> chunks, long pauseMs) {
    }

    private static final ConcurrentLinkedQueue<Upstream> UPSTREAM = new ConcurrentLinkedQueue<>();
    private static final List<String> SEEN_KEYS = new CopyOnWriteArrayList<>();
    private static final AtomicBoolean UPSTREAM_CLOSED_EARLY = new AtomicBoolean();
    private static final HttpServer STUB;

    static {
        try {
            STUB = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        } catch (IOException ex) {
            throw new UncheckedIOException(ex);
        }
        STUB.createContext("/", ChatStreamLoggingIntegrationTest::answer);
        STUB.setExecutor(java.util.concurrent.Executors.newCachedThreadPool());
        STUB.start();
    }

    private static void answer(HttpExchange exchange) throws IOException {
        exchange.getRequestBody().readAllBytes();
        SEEN_KEYS.add(exchange.getRequestHeaders().getFirst("x-goog-api-key"));
        Upstream upstream = UPSTREAM.poll();
        if (upstream == null) {
            upstream = new Upstream(500, List.of("{}"), 0);
        }
        if (upstream.status() != 200) {
            byte[] bytes = upstream.chunks().get(0).getBytes(StandardCharsets.UTF_8);
            exchange.getResponseHeaders().add("Content-Type", "application/json");
            exchange.sendResponseHeaders(upstream.status(), bytes.length);
            exchange.getResponseBody().write(bytes);
            exchange.close();
            return;
        }
        exchange.getResponseHeaders().add("Content-Type", "text/event-stream");
        exchange.sendResponseHeaders(200, 0);
        OutputStream out = exchange.getResponseBody();
        try {
            for (String chunk : upstream.chunks()) {
                out.write(("data: " + chunk + "\r\n\r\n").getBytes(StandardCharsets.UTF_8));
                out.flush();
                Thread.sleep(upstream.pauseMs());
            }
        } catch (IOException ex) {
            UPSTREAM_CLOSED_EARLY.set(true);
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
        } finally {
            exchange.close();
        }
    }

    @DynamicPropertySource
    static void geminiStub(DynamicPropertyRegistry registry) {
        registry.add("voxa.gemini.base-url", () -> "http://127.0.0.1:" + STUB.getAddress().getPort());
    }

    @AfterAll
    static void stopStub() {
        STUB.stop(0);
    }

    @BeforeEach
    void clearStub() {
        UPSTREAM.clear();
        SEEN_KEYS.clear();
        UPSTREAM_CLOSED_EARLY.set(false);
    }

    @LocalServerPort
    private int port;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private JdbcTemplate jdbc;

    private static String text(String text) {
        return "{\"candidates\":[{\"content\":{\"role\":\"model\",\"parts\":[{\"text\":\"" + text
                + "\"}]},\"index\":0}]}";
    }

    private static String finish(String reason) {
        return "{\"candidates\":[{\"content\":{\"role\":\"model\",\"parts\":[]},\"finishReason\":\"" + reason
                + "\",\"index\":0}],\"usageMetadata\":{\"totalTokenCount\":9}}";
    }

    private String register() throws Exception {
        String email = "slog-" + UUID.randomUUID() + "@example.com";
        HttpResponse<String> response = HttpClient.newHttpClient().send(HttpRequest.newBuilder(
                        URI.create("http://localhost:" + port + "/api/v1/auth/register"))
                .header("Content-Type", "application/json")
                .POST(HttpRequest.BodyPublishers.ofString("{\"email\":\"" + email + "\",\"password\":\"" + PASSWORD
                        + "\",\"displayName\":\"Sl\"}")).build(), HttpResponse.BodyHandlers.ofString());
        return TestConsent.grant(port, objectMapper.readTree(response.body()).get("accessToken").asText());
    }

    private String conversation(String token) throws Exception {
        HttpResponse<String> response = HttpClient.newHttpClient().send(HttpRequest.newBuilder(
                        URI.create("http://localhost:" + port + "/api/v1/conversations"))
                .header("Authorization", "Bearer " + token)
                .POST(HttpRequest.BodyPublishers.noBody()).build(), HttpResponse.BodyHandlers.ofString());
        return objectMapper.readTree(response.body()).get("id").asText();
    }

    /** The assertion under test: no secret in any captured line. */
    private static void assertNoSecrets(String logs, String token) {
        assertThat(logs).doesNotContain(PROMPT).doesNotContain(REPLY).doesNotContain(KEY).doesNotContain(token);
    }

    @Test
    void streamsNeverLogContentTokensOrTheKeyWithEverythingRaised(CapturedOutput output) throws Exception {
        String token = register();
        String id = conversation(token);
        String path = "/api/v1/conversations/" + id + "/chat/stream";
        SseTestClient sse = new SseTestClient(port);

        // 1. Success: two chunks, the reply marker whole in the second, then a STOP chunk with usage.
        UPSTREAM.add(new Upstream(200, List.of(text("Here: "), text(REPLY), finish("STOP")), 20));
        SseTestClient.Reply ok = sse.post(path, "{\"content\":\"" + PROMPT + " one\"}", token);
        assertThat(ok.names()).containsExactly("delta", "delta", "done");
        assertThat(ok.raw()).contains(REPLY);

        // 2. Mid-stream failure: text, then an upstream error chunk that echoes the prompt.
        UPSTREAM.add(new Upstream(200, List.of(text(REPLY + " partial"),
                "{\"error\":{\"code\":500,\"message\":\"failed on " + PROMPT + "\",\"status\":\"INTERNAL\"}}"), 20));
        SseTestClient.Reply broken = sse.post(path, "{\"content\":\"" + PROMPT + " two\"}", token);
        assertThat(broken.names()).containsExactly("delta", "error");
        assertThat(broken.raw()).doesNotContain(PROMPT);

        // 3. Client disconnect after the first delta of a long stream.
        List<String> many = new java.util.ArrayList<>();
        for (int i = 0; i < 200; i++) {
            many.add(text(REPLY + " w" + i + " "));
        }
        UPSTREAM.add(new Upstream(200, many, 30));
        String read = sse.postAndDisconnectAfter(path, "{\"content\":\"" + PROMPT + " three\"}", token,
                "event:delta");
        assertThat(read).contains("event:delta");
        // The upstream call is cancelled: the stub's write fails long before its 200 chunks.
        await().atMost(Duration.ofSeconds(10)).untilTrue(UPSTREAM_CLOSED_EARLY);

        assertThat(SEEN_KEYS).hasSize(3).containsOnly(KEY);
        assertThat(jdbc.queryForObject("select count(*) from messages where conversation_id = ?::uuid",
                Integer.class, id)).isEqualTo(2);

        String logs = output.getAll();
        // Non-vacuous: the raised loggers wrote, through the real provider, WebClient, Tomcat and Hibernate.
        assertThat(logs).contains("AI stream for conversation " + id)
                .contains("AI stream error for conversation " + id)
                .contains("client disconnected")
                .contains("insert into messages")
                .contains("o.a.")
                .contains("o.s.w.")
                .contains("reactor.core")
                // The fixed reason label of the upstream error chunk: the real provider parsed the stream.
                .contains("stream_error_500");
        assertNoSecrets(logs, token);
    }

    @Test
    void negativeControlTheCheckCatchesALeak(CapturedOutput output) throws Exception {
        String token = register();
        // A deliberately leaking line through a raised logger the stream path uses: the same check must fail.
        LoggerFactory.getLogger("reactor.netty.http.client.HttpClientOperations").info("leak {}", REPLY);
        LoggerFactory.getLogger("org.springframework.web.servlet.DispatcherServlet").debug("leak Bearer {}", token);
        String logs = output.getAll();
        assertThat(logs).contains(REPLY).contains(token);
        assertThatThrownBy(() -> assertNoSecrets(logs, token)).isInstanceOf(AssertionError.class);
    }
}

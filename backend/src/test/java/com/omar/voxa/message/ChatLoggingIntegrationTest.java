package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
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
 * The privacy pins of application.yml under load: the REAL {@code GeminiProvider} and {@code RestClient} talk to
 * a local stub server (never Google), against Postgres, with Spring at DEBUG and Hibernate (and the rest of
 * {@code org.*}) at TRACE. Sentinels for the user content, the assistant reply and the API key must appear in no
 * log line, on the success path and on a 5xx -> retry -> 4xx path whose upstream error bodies echo the prompt.
 * Positive checks prove the raised loggers really wrote (the test is not vacuous).
 *
 * <p>The streaming path has its own real-stack capture with everything at TRACE: {@code ChatStreamLoggingIntegrationTest}.
 *
 * <p>Negative control (recorded in build.md): removing any of the privacy pins from application.yml makes this
 * test fail.
 */
@ExtendWith(OutputCaptureExtension.class)
@DirtiesContext
@TestPropertySource(properties = {
        "logging.level.org=TRACE",
        "logging.level.org.springframework=DEBUG",
        "logging.level.org.hibernate=TRACE",
        "logging.level.org.apache=INFO",
        "logging.level.org.testcontainers=INFO",
        "logging.level.com.omar.voxa=DEBUG",
        "voxa.gemini.api-key=" + ChatLoggingIntegrationTest.KEY,
        "voxa.gemini.chat-model=test-model",
        "voxa.gemini.retry-backoff=PT0.05S"})
class ChatLoggingIntegrationTest extends PostgresIntegrationTestBase {

    static final String KEY = "SENTINEL-KEY-7d2f";
    private static final String CONTENT = "SENTINEL-USER-a91c";
    private static final String REPLY = "SENTINEL-REPLY-3be0";
    private static final String PASSWORD = "log-flow-pass-7";

    private record Canned(int status, String body) {
    }

    private static final ConcurrentLinkedQueue<Canned> UPSTREAM = new ConcurrentLinkedQueue<>();
    private static final List<String> SEEN_KEYS = new CopyOnWriteArrayList<>();
    private static final HttpServer STUB;

    static {
        try {
            STUB = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        } catch (IOException ex) {
            throw new UncheckedIOException(ex);
        }
        STUB.createContext("/", ChatLoggingIntegrationTest::answer);
        STUB.start();
    }

    private static void answer(HttpExchange exchange) throws IOException {
        exchange.getRequestBody().readAllBytes();
        SEEN_KEYS.add(exchange.getRequestHeaders().getFirst("x-goog-api-key"));
        Canned canned = UPSTREAM.poll();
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
    static void geminiStub(DynamicPropertyRegistry registry) {
        registry.add("voxa.gemini.base-url", () -> "http://127.0.0.1:" + STUB.getAddress().getPort());
    }

    /** The stub belongs to this class (its context is discarded too, see {@code @DirtiesContext}). */
    @AfterAll
    static void stopStub() {
        STUB.stop(0);
    }

    @BeforeEach
    void clearStub() {
        UPSTREAM.clear();
        SEEN_KEYS.clear();
    }

    @LocalServerPort
    private int port;

    @Autowired
    private ObjectMapper objectMapper;

    private final HttpClient http = HttpClient.newHttpClient();

    private record Reply(int status, JsonNode body) {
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
        return new Reply(response.statusCode(),
                response.body().isEmpty() ? null : objectMapper.readTree(response.body()));
    }

    private static String reply(String text) {
        return "{\"candidates\":[{\"content\":{\"role\":\"model\",\"parts\":[{\"text\":\"" + text
                + "\"}]},\"finishReason\":\"STOP\",\"index\":0}]}";
    }

    /** Upstream errors that echo the prompt: they must not reach the logs either. */
    private static String upstreamError(int code, String status) {
        return "{\"error\":{\"code\":" + code + ",\"message\":\"cannot handle " + CONTENT + "\",\"status\":\""
                + status + "\"}}";
    }

    @Test
    void contentReplyAndKeyNeverReachTheLogsWithLoggersRaised(CapturedOutput output) throws Exception {
        String email = "log-" + UUID.randomUUID() + "@example.com";
        String token = send("POST", "/api/v1/auth/register", "{\"email\":\"" + email + "\",\"password\":\""
                + PASSWORD + "\",\"displayName\":\"Lo\"}", null).body().get("accessToken").asText();
        TestConsent.grant(port, token);
        String id = send("POST", "/api/v1/conversations", null, token).body().get("id").asText();

        // Success: the reply is stored and read back (extract path).
        UPSTREAM.add(new Canned(200, reply(REPLY)));
        Reply ok = send("POST", "/api/v1/conversations/" + id + "/chat", "{\"content\":\"" + CONTENT + " one\"}",
                token);
        assertThat(ok.status()).isEqualTo(201);
        assertThat(ok.body().at("/assistantMessage/content").asText()).isEqualTo(REPLY);
        assertThat(send("GET", "/api/v1/conversations/" + id + "/messages", null, token).status()).isEqualTo(200);

        // 5xx (retried) then 4xx: 502, nothing stored; the history (with the reply) is sent upstream again.
        UPSTREAM.add(new Canned(500, upstreamError(500, "INTERNAL")));
        UPSTREAM.add(new Canned(400, upstreamError(400, "INVALID_ARGUMENT")));
        Reply failed = send("POST", "/api/v1/conversations/" + id + "/chat",
                "{\"content\":\"" + CONTENT + " two\"}", token);
        assertThat(failed.status()).isEqualTo(502);
        assertThat(failed.body().toString()).doesNotContain(CONTENT).doesNotContain(KEY);

        assertThat(SEEN_KEYS).hasSize(3).containsOnly(KEY);

        String logs = output.getAll();
        // Non-vacuous: the raised loggers wrote, and the flow went through the real provider.
        assertThat(logs).contains("insert into messages")
                .contains("Gemini attempt 1 failed")
                .contains("AI provider error: http_400")
                .contains("Completed 201")
                .contains("o.h.");
        // No sentinel anywhere.
        assertThat(logs).doesNotContain(CONTENT).doesNotContain(REPLY).doesNotContain(KEY);

        // The pins hold even with the parents raised (and keep holding for loggers this flow did not hit).
        assertThat(LoggerFactory.getLogger("org.hibernate.SQL").isDebugEnabled()).isTrue();
        assertThat(LoggerFactory.getLogger("org.hibernate.orm.jdbc.bind").isTraceEnabled()).isFalse();
        assertThat(LoggerFactory.getLogger("org.hibernate.orm.jdbc.extract").isTraceEnabled()).isFalse();
        assertThat(LoggerFactory.getLogger("org.springframework.web.client.DefaultRestClient").isDebugEnabled())
                .isFalse();
        assertThat(LoggerFactory.getLogger("org.postgresql.core.v3.QueryExecutorImpl").isDebugEnabled()).isFalse();
        assertThat(LoggerFactory.getLogger("org.hibernate.resource.jdbc.internal.ResourceRegistryStandardImpl")
                .isTraceEnabled()).isFalse();
        assertThat(LoggerFactory.getLogger("org.hibernate.internal.util.EntityPrinter").isDebugEnabled()).isFalse();
    }
}

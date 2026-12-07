package com.omar.voxa.ai;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CopyOnWriteArrayList;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.web.client.RestClient;
import org.springframework.web.reactive.function.client.WebClient;

/** Against a local JDK HttpServer: never the real Gemini host. */
@ExtendWith(OutputCaptureExtension.class)
class GeminiProviderTest {

    private static final String KEY = "SENTINEL-KEY-4a7c";
    private static final String MODEL = "test-model";
    private static final String PROMPT = "SENTINEL-PROMPT-77";
    private static final List<AiMessage> HISTORY = List.of(new AiMessage(AiMessage.Role.USER, PROMPT));

    private record Canned(int status, String body, long delayMs, Map<String, String> headers) {
        static Canned of(int status, String fixture) {
            return new Canned(status, GeminiFixtures.read(fixture), 0, Map.of());
        }
    }

    private record Seen(String method, String path, String query, String key, String body) {
    }

    private HttpServer server;
    private final ConcurrentLinkedQueue<Canned> responses = new ConcurrentLinkedQueue<>();
    private final List<Seen> seen = new CopyOnWriteArrayList<>();

    @BeforeEach
    void start() throws IOException {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/", this::handle);
        server.start();
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    private void handle(HttpExchange exchange) throws IOException {
        String body = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
        seen.add(new Seen(exchange.getRequestMethod(), exchange.getRequestURI().getPath(),
                exchange.getRequestURI().getRawQuery(), exchange.getRequestHeaders().getFirst("x-goog-api-key"), body));
        Canned canned = responses.poll();
        if (canned == null) {
            canned = new Canned(500, "{}", 0, Map.of());
        }
        try {
            Thread.sleep(canned.delayMs());
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
        }
        byte[] bytes = canned.body().getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().add("Content-Type", "application/json");
        canned.headers().forEach((k, v) -> exchange.getResponseHeaders().add(k, v));
        try {
            exchange.sendResponseHeaders(canned.status(), bytes.length);
            exchange.getResponseBody().write(bytes);
        } catch (IOException ignored) {
            // client gave up (timeout test)
        }
        exchange.close();
    }

    private GeminiProvider provider(String key, String model, Duration readTimeout) {
        AiProperties properties = new AiProperties(key, model, null,
                "http://127.0.0.1:" + server.getAddress().getPort(), Duration.ofSeconds(2), readTimeout,
                Duration.ofMillis(500), 1000);
        return new GeminiProvider(properties, new ObjectMapper(), RestClient.builder(), WebClient.builder());
    }

    private GeminiProvider provider() {
        return provider(KEY, MODEL, Duration.ofSeconds(5));
    }

    @Test
    void sendsKeyInHeaderOnlyAndReturnsReply() {
        responses.add(Canned.of(200, "success.json"));

        assertThat(provider().chat("persona", HISTORY)).isEqualTo("Two dogs have 8 paws.");

        assertThat(seen).hasSize(1);
        Seen request = seen.get(0);
        assertThat(request.method()).isEqualTo("POST");
        assertThat(request.path()).isEqualTo("/v1beta/models/test-model:generateContent");
        assertThat(request.query()).isNull();
        assertThat(request.key()).isEqualTo(KEY);
        assertThat(request.body()).contains("\"systemInstruction\"").contains("\"role\":\"user\"");
    }

    @Test
    void retriesOnceOn5xxWithBackoffThenSucceeds() {
        responses.add(Canned.of(500, "error-500.json"));
        responses.add(Canned.of(200, "success.json"));

        long started = System.nanoTime();
        assertThat(provider().chat("persona", HISTORY)).isEqualTo("Two dogs have 8 paws.");
        long elapsedMs = (System.nanoTime() - started) / 1_000_000;

        assertThat(seen).hasSize(2);
        assertThat(elapsedMs).isGreaterThanOrEqualTo(500);
    }

    @Test
    void twoFailuresAreAProviderError() {
        responses.add(Canned.of(500, "error-500.json"));
        responses.add(Canned.of(503, "error-500.json"));

        assertThatThrownBy(() -> provider().chat("persona", HISTORY)).isInstanceOf(AiProviderErrorException.class);
        assertThat(seen).hasSize(2);
    }

    @Test
    void status429IsBusyWithoutRetry() {
        responses.add(Canned.of(429, "error-429-retry-delay.json"));

        assertThatThrownBy(() -> provider().chat("persona", HISTORY))
                .isInstanceOfSatisfying(AiProviderBusyException.class,
                        busy -> assertThat(busy.retryAfterSeconds()).isEqualTo(17));
        assertThat(seen).hasSize(1);
    }

    @Test
    void status429WithoutHintDefaultsTo30Seconds() {
        responses.add(Canned.of(429, "error-429.json"));

        assertThatThrownBy(() -> provider().chat("persona", HISTORY))
                .isInstanceOfSatisfying(AiProviderBusyException.class,
                        busy -> assertThat(busy.retryAfterSeconds()).isEqualTo(30));
    }

    @Test
    void status4xxIsAnErrorWithoutRetry() {
        responses.add(Canned.of(400, "error-400-bad-key.json"));

        assertThatThrownBy(() -> provider().chat("persona", HISTORY)).isInstanceOf(AiProviderErrorException.class);
        assertThat(seen).hasSize(1);
    }

    @Test
    void timeoutIsAnErrorWithoutRetry() {
        responses.add(new Canned(200, GeminiFixtures.read("success.json"), 1500, Map.of()));

        assertThatThrownBy(() -> provider(KEY, MODEL, Duration.ofMillis(300)).chat("persona", HISTORY))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("timeout"));
        assertThat(seen).hasSize(1);
    }

    @Test
    void malformedBodyIsAnError() {
        responses.add(Canned.of(200, "malformed.json"));

        assertThatThrownBy(() -> provider().chat("persona", HISTORY)).isInstanceOf(AiProviderErrorException.class);
    }

    @Test
    void connectionFailureIsRetriedOnceThenError() {
        GeminiProvider provider = provider();
        server.stop(0);

        assertThatThrownBy(() -> provider.chat("persona", HISTORY))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("connection_failure"));
    }

    @Test
    void unconfiguredNeverCallsOut() {
        assertThatThrownBy(() -> provider("", MODEL, Duration.ofSeconds(1)).chat("persona", HISTORY))
                .isInstanceOf(AiProviderErrorException.class);
        assertThatThrownBy(() -> provider(KEY, "TODO-confirm-current-model-id", Duration.ofSeconds(1))
                .chat("persona", HISTORY)).isInstanceOf(AiProviderErrorException.class);
        assertThat(seen).isEmpty();
    }

    @Test
    void neverLogsKeyOrPrompt(CapturedOutput output) {
        responses.add(Canned.of(500, "error-500.json"));
        responses.add(Canned.of(400, "error-400-bad-key.json"));

        assertThatThrownBy(() -> provider().chat("persona", HISTORY))
                .isInstanceOf(AiProviderErrorException.class)
                .satisfies(ex -> assertThat(ex.getMessage()).doesNotContain(KEY).doesNotContain(PROMPT));

        // Positive control: the retry line was logged.
        assertThat(output.getAll()).contains("Gemini attempt 1 failed");
        assertThat(output.getAll()).doesNotContain(KEY).doesNotContain(PROMPT).doesNotContain("API key not valid");
    }

    @Test
    void defaultsMatchTheSpec() {
        AiProperties defaults = new AiProperties("k", "m", null, "https://generativelanguage.googleapis.com",
                Duration.ofSeconds(5), Duration.ofSeconds(30), Duration.ofMillis(500), 1000);
        assertThat(defaults.toString()).contains("apiKey=****").doesNotContain("apiKey=k");
        assertThat(defaults.configured()).isTrue();
    }
}

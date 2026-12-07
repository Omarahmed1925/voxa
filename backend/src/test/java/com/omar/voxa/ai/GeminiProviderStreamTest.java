package com.omar.voxa.ai;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.io.OutputStream;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.Map;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CopyOnWriteArrayList;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.Executors;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.web.client.RestClient;
import org.springframework.web.reactive.function.client.WebClient;

/**
 * {@link GeminiProvider#stream} against a local JDK HttpServer that writes SSE chunks with pauses (never Google).
 * Framing per research 006 section 1: {@code data:} events, no event names, no [DONE], errors before the stream as
 * plain JSON statuses and during it as {@code {"error":...}} data chunks.
 */
@ExtendWith(OutputCaptureExtension.class)
class GeminiProviderStreamTest {

    private static final String KEY = "SENTINEL-KEY-b3e1";
    private static final String PROMPT = "SENTINEL-PROMPT-c4";
    private static final List<AiMessage> HISTORY = List.of(new AiMessage(AiMessage.Role.USER, PROMPT));

    /** A canned answer: a status and, for 200, SSE data payloads written {@code pauseMs} apart. */
    private record Canned(int status, List<String> chunks, long pauseMs, String separator, Map<String, String> headers) {
        static Canned sse(long pauseMs, String... chunks) {
            return new Canned(200, List.of(chunks), pauseMs, "\n\n", Map.of());
        }

        static Canned error(int status, String fixture) {
            return new Canned(status, List.of(GeminiFixtures.read(fixture)), 0, "", Map.of());
        }
    }

    private record Seen(String path, String query, String key, String accept, String body) {
    }

    private HttpServer server;
    private final ConcurrentLinkedQueue<Canned> responses = new ConcurrentLinkedQueue<>();
    private final List<Seen> seen = new CopyOnWriteArrayList<>();
    private final CountDownLatch upstreamClosedEarly = new CountDownLatch(1);

    @BeforeEach
    void start() throws IOException {
        server = HttpServer.create(new InetSocketAddress("127.0.0.1", 0), 0);
        server.createContext("/", this::handle);
        server.setExecutor(Executors.newCachedThreadPool());
        server.start();
    }

    @AfterEach
    void stop() {
        server.stop(0);
    }

    private void handle(HttpExchange exchange) throws IOException {
        String body = new String(exchange.getRequestBody().readAllBytes(), StandardCharsets.UTF_8);
        seen.add(new Seen(exchange.getRequestURI().getPath(), exchange.getRequestURI().getRawQuery(),
                exchange.getRequestHeaders().getFirst("x-goog-api-key"),
                exchange.getRequestHeaders().getFirst("Accept"), body));
        Canned canned = responses.poll();
        if (canned == null) {
            canned = Canned.error(500, "error-500.json");
        }
        canned.headers().forEach((k, v) -> exchange.getResponseHeaders().add(k, v));
        try {
            if (canned.status() != 200) {
                byte[] bytes = canned.chunks().get(0).getBytes(StandardCharsets.UTF_8);
                exchange.getResponseHeaders().add("Content-Type", "application/json");
                exchange.sendResponseHeaders(canned.status(), bytes.length);
                exchange.getResponseBody().write(bytes);
                return;
            }
            exchange.getResponseHeaders().add("Content-Type", "text/event-stream");
            exchange.sendResponseHeaders(200, 0);
            OutputStream out = exchange.getResponseBody();
            for (String chunk : canned.chunks()) {
                out.write(("data: " + chunk + canned.separator()).getBytes(StandardCharsets.UTF_8));
                out.flush();
                Thread.sleep(canned.pauseMs());
            }
        } catch (IOException ex) {
            upstreamClosedEarly.countDown();
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
        } finally {
            exchange.close();
        }
    }

    private GeminiProvider provider(Duration idleTimeout) {
        AiProperties properties = new AiProperties(KEY, "test-model", null,
                "http://127.0.0.1:" + server.getAddress().getPort(), Duration.ofSeconds(2), idleTimeout,
                Duration.ofMillis(200), 1000);
        return new GeminiProvider(properties, new ObjectMapper(), RestClient.builder(), WebClient.builder());
    }

    private GeminiProvider provider() {
        return provider(Duration.ofSeconds(5));
    }

    private static String text(String text) {
        return "{\"candidates\":[{\"content\":{\"role\":\"model\",\"parts\":[{\"text\":\"" + text
                + "\"}]},\"index\":0}]}";
    }

    private static String finish(String reason) {
        return "{\"candidates\":[{\"content\":{\"role\":\"model\",\"parts\":[]},\"finishReason\":\"" + reason
                + "\",\"index\":0}],\"usageMetadata\":{\"promptTokenCount\":3,\"totalTokenCount\":9}}";
    }

    private static String textAndFinish(String text, String reason) {
        return "{\"candidates\":[{\"content\":{\"role\":\"model\",\"parts\":[{\"text\":\"" + text
                + "\"}]},\"finishReason\":\"" + reason + "\",\"index\":0}]}";
    }

    @Test
    void streamsEachChunkAsADeltaWithTheKeyInTheHeaderOnly() {
        responses.add(Canned.sse(10, text("Two dogs "), text("have "), "{\"candidates\":[{\"content\":{\"parts\":"
                + "[{\"text\":\"thinking\",\"thought\":true}]}}]}", textAndFinish("8 paws.", "STOP")));
        List<String> deltas = new ArrayList<>();

        String reply = provider().stream("persona", HISTORY, deltas::add);

        assertThat(deltas).containsExactly("Two dogs ", "have ", "8 paws.");
        assertThat(reply).isEqualTo("Two dogs have 8 paws.");
        Seen request = seen.get(0);
        assertThat(request.path()).isEqualTo("/v1beta/models/test-model:streamGenerateContent");
        assertThat(request.query()).isEqualTo("alt=sse");
        assertThat(request.key()).isEqualTo(KEY);
        assertThat(request.accept()).contains("text/event-stream");
        assertThat(request.body()).contains("\"systemInstruction\"").contains(PROMPT);
    }

    @Test
    void crlfFramingAndAChunkWithOnlyTheFinishAreHandled() {
        responses.add(new Canned(200, List.of(text("Hello"), text(" there"), finish("STOP")), 0, "\r\n\r\n",
                Map.of()));
        List<String> deltas = new ArrayList<>();

        assertThat(provider().stream("persona", HISTORY, deltas::add)).isEqualTo("Hello there");
        assertThat(deltas).containsExactly("Hello", " there");
    }

    @Test
    void readTimeoutIsPerChunkGapNotAWholeBodyDeadline() {
        // 6 chunks 200 ms apart = 1.2 s in total, with a 500 ms idle timeout: completes.
        responses.add(Canned.sse(200, text("a"), text("b"), text("c"), text("d"), text("e"), finish("STOP")));

        assertThat(provider(Duration.ofMillis(500)).stream("persona", HISTORY, delta -> { })).isEqualTo("abcde");
    }

    @Test
    void aGapLongerThanTheReadTimeoutIsATimeoutErrorWithoutRetry() {
        responses.add(Canned.sse(1500, text("first"), text("late")));
        List<String> deltas = new ArrayList<>();

        assertThatThrownBy(() -> provider(Duration.ofMillis(400)).stream("persona", HISTORY, deltas::add))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("timeout"));
        assertThat(deltas).containsExactly("first");
        assertThat(seen).hasSize(1);
    }

    @Test
    void status429IsBusyWithTheHintAndNoRetry() {
        responses.add(Canned.error(429, "error-429-retry-delay.json"));

        assertThatThrownBy(() -> provider().stream("persona", HISTORY, delta -> { }))
                .isInstanceOfSatisfying(AiProviderBusyException.class, busy -> {
                    assertThat(busy.retryAfterSeconds()).isEqualTo(17);
                    assertThat(busy.hintSeconds()).hasValue(17);
                });
        assertThat(seen).hasSize(1);
    }

    @Test
    void status429WithoutAHintIsBusyWithoutAClientHint() {
        responses.add(Canned.error(429, "error-429.json"));

        assertThatThrownBy(() -> provider().stream("persona", HISTORY, delta -> { }))
                .isInstanceOfSatisfying(AiProviderBusyException.class,
                        busy -> assertThat(busy.hintSeconds()).isEmpty());
    }

    @Test
    void status5xxBeforeAnyDeltaIsRetriedOnce() {
        responses.add(Canned.error(503, "error-500.json"));
        responses.add(Canned.sse(0, textAndFinish("ok", "STOP")));

        assertThat(provider().stream("persona", HISTORY, delta -> { })).isEqualTo("ok");
        assertThat(seen).hasSize(2);
    }

    @Test
    void status4xxIsAnErrorWithoutRetry() {
        responses.add(Canned.error(400, "error-400-bad-key.json"));

        assertThatThrownBy(() -> provider().stream("persona", HISTORY, delta -> { }))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("http_400"));
        assertThat(seen).hasSize(1);
    }

    @Test
    void anErrorChunkAfterADeltaIsAnErrorAndNeverRetried() {
        responses.add(Canned.sse(0, text("Part"),
                "{\"error\":{\"code\":503,\"message\":\"overloaded\",\"status\":\"UNAVAILABLE\"}}"));
        responses.add(Canned.sse(0, textAndFinish("should not be fetched", "STOP")));
        List<String> deltas = new ArrayList<>();

        assertThatThrownBy(() -> provider().stream("persona", HISTORY, deltas::add))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("stream_error_503"));
        assertThat(deltas).containsExactly("Part");
        assertThat(seen).hasSize(1);
    }

    @Test
    void anErrorChunkBeforeAnyDeltaFollowsTheRetryRule() {
        responses.add(Canned.sse(0, "{\"error\":{\"code\":500,\"message\":\"x\",\"status\":\"INTERNAL\"}}"));
        responses.add(Canned.sse(0, textAndFinish("second try", "STOP")));

        assertThat(provider().stream("persona", HISTORY, delta -> { })).isEqualTo("second try");
        assertThat(seen).hasSize(2);
    }

    @Test
    void aSafetyFinishAfterPartialTextIsAnError() {
        responses.add(Canned.sse(0, text("Some text "), textAndFinish("", "SAFETY")));
        List<String> deltas = new ArrayList<>();

        assertThatThrownBy(() -> provider().stream("persona", HISTORY, deltas::add))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("finish_safety"));
        assertThat(deltas).containsExactly("Some text ");
    }

    @Test
    void aBlockedPromptIsAnError() {
        responses.add(Canned.sse(0, "{\"promptFeedback\":{\"blockReason\":\"SAFETY\"}}"));

        assertThatThrownBy(() -> provider().stream("persona", HISTORY, delta -> { }))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("prompt_blocked"));
    }

    @Test
    void anEmptyAnswerIsAnError() {
        responses.add(Canned.sse(0, text("  "), finish("STOP")));

        assertThatThrownBy(() -> provider().stream("persona", HISTORY, delta -> { }))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("empty_reply"));
    }

    @Test
    void continuationAndMaxTokensAreNormalEnds() {
        responses.add(Canned.sse(0, textAndFinish("Long answer", "CONTINUATION")));
        responses.add(Canned.sse(0, textAndFinish("Cut answer", "MAX_TOKENS")));

        assertThat(provider().stream("persona", HISTORY, delta -> { })).isEqualTo("Long answer");
        assertThat(provider().stream("persona", HISTORY, delta -> { })).isEqualTo("Cut answer");
    }

    @Test
    void aFailingConsumerCancelsTheUpstreamAndItsExceptionPropagatesUnchanged() throws Exception {
        List<String> many = new ArrayList<>();
        for (int i = 0; i < 300; i++) {
            many.add(text("w" + i + " "));
        }
        responses.add(new Canned(200, many, 20, "\n\n", Map.of()));
        IllegalStateException gone = new IllegalStateException("client gone");

        assertThatThrownBy(() -> provider().stream("persona", HISTORY, delta -> {
            throw gone;
        })).isSameAs(gone);
        assertThat(upstreamClosedEarly.await(5, TimeUnit.SECONDS)).isTrue();
        assertThat(seen).hasSize(1);
    }

    @Test
    void interruptingTheCallingThreadCancelsPromptly() throws Exception {
        responses.add(Canned.sse(10_000, text("first"), text("never")));
        AtomicReference<Throwable> thrown = new AtomicReference<>();
        CountDownLatch firstDelta = new CountDownLatch(1);
        Thread caller = new Thread(() -> {
            try {
                provider().stream("persona", HISTORY, delta -> firstDelta.countDown());
            } catch (Throwable ex) {
                thrown.set(ex);
            }
        });
        caller.start();
        assertThat(firstDelta.await(5, TimeUnit.SECONDS)).isTrue();

        long started = System.nanoTime();
        caller.interrupt();
        caller.join(3000);

        assertThat(caller.isAlive()).isFalse();
        assertThat((System.nanoTime() - started) / 1_000_000).isLessThan(2000);
        assertThat(thrown.get()).isInstanceOfSatisfying(AiProviderErrorException.class,
                error -> assertThat(error.reason()).isEqualTo("cancelled"));
    }

    @Test
    void connectionFailureBeforeAnyDeltaIsRetriedOnceThenError() {
        GeminiProvider provider = provider();
        server.stop(0);

        assertThatThrownBy(() -> provider.stream("persona", HISTORY, delta -> { }))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("connection_failure"));
    }

    @Test
    void unconfiguredNeverCallsOut() {
        AiProperties properties = new AiProperties("", "test-model", null, "http://127.0.0.1:1",
                Duration.ofSeconds(1), Duration.ofSeconds(1), Duration.ofMillis(1), 10);
        GeminiProvider provider = new GeminiProvider(properties, new ObjectMapper(), RestClient.builder(),
                WebClient.builder());

        assertThatThrownBy(() -> provider.stream("persona", HISTORY, delta -> { }))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("not_configured"));
        assertThat(seen).isEmpty();
    }

    @Test
    void neverLogsKeyPromptOrReply(CapturedOutput output) {
        responses.add(Canned.error(500, "error-500.json"));
        responses.add(Canned.sse(0, text("SENTINEL-REPLY-9e"),
                "{\"error\":{\"code\":400,\"message\":\"bad " + PROMPT + "\",\"status\":\"INVALID_ARGUMENT\"}}"));

        assertThatThrownBy(() -> provider().stream("persona", HISTORY, delta -> { }))
                .isInstanceOf(AiProviderErrorException.class)
                .satisfies(ex -> assertThat(ex.getMessage()).doesNotContain(KEY).doesNotContain(PROMPT));

        assertThat(output.getAll()).contains("Gemini stream attempt 1 failed");
        assertThat(output.getAll()).doesNotContain(KEY).doesNotContain(PROMPT).doesNotContain("SENTINEL-REPLY-9e");
    }
}

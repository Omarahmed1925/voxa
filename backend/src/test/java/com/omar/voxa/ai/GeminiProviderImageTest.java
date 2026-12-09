package com.omar.voxa.ai;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.sun.net.httpserver.HttpExchange;
import com.sun.net.httpserver.HttpServer;
import java.io.IOException;
import java.net.InetSocketAddress;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.Base64;
import java.util.List;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.CopyOnWriteArrayList;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.web.client.RestClient;
import org.springframework.util.unit.DataSize;
import org.springframework.web.reactive.function.client.WebClient;

/**
 * Image generation and intent classification against a local JDK HttpServer (never the real Gemini host). The retry
 * backoff is an injected recorder: no test sleeps for it.
 */
@ExtendWith(OutputCaptureExtension.class)
class GeminiProviderImageTest {

    private static final String KEY = "SENTINEL-KEY-91aa";
    private static final String PROMPT = "SENTINEL-IMAGE-PROMPT-5c";
    private static final byte[] PNG = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n', 1, 2, 3, 4};
    private static final String PNG_BASE64 = Base64.getEncoder().encodeToString(PNG);

    private record Canned(int status, String body, long delayMs) {
    }

    private record Seen(String path, String key, JsonNode body) {
    }

    private final ObjectMapper objectMapper = new ObjectMapper();
    private HttpServer server;
    private final ConcurrentLinkedQueue<Canned> responses = new ConcurrentLinkedQueue<>();
    private final List<Seen> seen = new CopyOnWriteArrayList<>();
    private final List<Duration> sleeps = new CopyOnWriteArrayList<>();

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
        byte[] request = exchange.getRequestBody().readAllBytes();
        seen.add(new Seen(exchange.getRequestURI().getPath(), exchange.getRequestHeaders().getFirst("x-goog-api-key"),
                objectMapper.readTree(request)));
        Canned canned = responses.poll();
        if (canned == null) {
            canned = new Canned(500, "{}", 0);
        }
        try {
            Thread.sleep(canned.delayMs());
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
        }
        byte[] bytes = canned.body().getBytes(StandardCharsets.UTF_8);
        exchange.getResponseHeaders().add("Content-Type", "application/json");
        try {
            exchange.sendResponseHeaders(canned.status(), bytes.length);
            exchange.getResponseBody().write(bytes);
        } catch (IOException ignored) {
            // client gave up (timeout test)
        }
        exchange.close();
    }

    private GeminiProvider provider(String imageModel, String apiVersion, Duration imageTimeout, String intentModel) {
        return provider(imageModel, apiVersion, imageTimeout, intentModel, Duration.ofSeconds(5),
                DataSize.ofMegabytes(8));
    }

    private GeminiProvider provider(String imageModel, String apiVersion, Duration imageTimeout, String intentModel,
            Duration intentTimeout, DataSize maxImageBytes) {
        AiProperties properties = new AiProperties(KEY, "chat-model", imageModel,
                "http://127.0.0.1:" + server.getAddress().getPort(), Duration.ofSeconds(2), Duration.ofSeconds(5),
                Duration.ofMillis(500), 1000, apiVersion, imageTimeout, "1K", "1:1", intentModel, 256, intentTimeout,
                maxImageBytes);
        return new GeminiProvider(properties, objectMapper, RestClient.builder(), WebClient.builder(), sleeps::add);
    }

    private GeminiProvider provider() {
        return provider("image-model", "v1beta", Duration.ofSeconds(5), "intent-model");
    }

    private static String imageResponse(String finishReason, String parts) {
        return "{\"candidates\":[{\"content\":{\"role\":\"model\",\"parts\":[" + parts + "]},\"finishReason\":\""
                + finishReason + "\",\"index\":0}]}";
    }

    private static String inline(String mime, String data) {
        return "{\"inlineData\":{\"mimeType\":\"" + mime + "\",\"data\":\"" + data + "\"}}";
    }

    @Test
    void sendsModalitiesAndImageConfigToTheImageModelAndDecodesTheLastNonThoughtImage() {
        String thought = "{\"thought\":true," + inline("image/png", Base64.getEncoder().encodeToString(new byte[] {9}))
                .substring(1);
        responses.add(new Canned(200, imageResponse("STOP", "{\"text\":\"Here it is\"}," + thought + ","
                + inline("image/png", PNG_BASE64)), 0));

        GeneratedImage image = provider().generateImage(PROMPT);

        assertThat(image.bytes()).isEqualTo(PNG);
        assertThat(image.declaredMimeType()).isEqualTo("image/png");
        assertThat(image.toString()).doesNotContain(PNG_BASE64);
        assertThat(seen).hasSize(1);
        Seen request = seen.get(0);
        assertThat(request.path()).isEqualTo("/v1beta/models/image-model:generateContent");
        assertThat(request.key()).isEqualTo(KEY);
        assertThat(request.body().at("/contents/0/parts/0/text").asText()).isEqualTo(PROMPT);
        assertThat(request.body().at("/generationConfig/responseModalities").toString())
                .isEqualTo("[\"TEXT\",\"IMAGE\"]");
        assertThat(request.body().at("/generationConfig/imageConfig/aspectRatio").asText()).isEqualTo("1:1");
        assertThat(request.body().at("/generationConfig/imageConfig/imageSize").asText()).isEqualTo("1K");
        assertThat(request.body().has("systemInstruction")).isFalse();
    }

    @Test
    void apiVersionIsConfigurableForBothV1AndV1beta() {
        responses.add(new Canned(200, imageResponse("STOP", inline("image/png", PNG_BASE64)), 0));
        responses.add(new Canned(200, imageResponse("STOP", inline("image/png", PNG_BASE64)), 0));

        provider("image-model", "v1", Duration.ofSeconds(5), null).generateImage(PROMPT);
        provider("image-model", "v1beta", Duration.ofSeconds(5), null).generateImage(PROMPT);

        assertThat(seen).extracting(Seen::path).containsExactly("/v1/models/image-model:generateContent",
                "/v1beta/models/image-model:generateContent");
    }

    @ParameterizedTest
    @ValueSource(strings = {"IMAGE_SAFETY", "IMAGE_PROHIBITED_CONTENT", "IMAGE_OTHER", "IMAGE_RECITATION", "NO_IMAGE",
            "SAFETY", "MAX_TOKENS", "SOMETHING_NEW"})
    void everyNonStopFinishIsATypedErrorWithoutRetry(String finishReason) {
        responses.add(new Canned(200, imageResponse(finishReason, inline("image/png", PNG_BASE64)), 0));

        assertThatThrownBy(() -> provider().generateImage(PROMPT))
                .isInstanceOfSatisfying(AiProviderErrorException.class, error -> assertThat(error.reason())
                        .isEqualTo("finish_" + finishReason.toLowerCase(java.util.Locale.ROOT)));
        assertThat(seen).hasSize(1);
    }

    @Test
    void blockedPromptNoImagePartAndBadBase64AreErrors() {
        responses.add(new Canned(200, "{\"promptFeedback\":{\"blockReason\":\"IMAGE_SAFETY\"}}", 0));
        responses.add(new Canned(200, imageResponse("STOP", "{\"text\":\"I can't draw that\"}"), 0));
        responses.add(new Canned(200, imageResponse("STOP", inline("text/html", PNG_BASE64)), 0));
        responses.add(new Canned(200, imageResponse("STOP", inline("image/png", "%%%not-base64%%%")), 0));
        responses.add(new Canned(200, imageResponse("STOP", inline("image/png", "%%%%")), 0));
        GeminiProvider provider = provider();

        assertThatThrownBy(() -> provider.generateImage(PROMPT)).isInstanceOfSatisfying(AiProviderErrorException.class,
                error -> assertThat(error.reason()).isEqualTo("prompt_blocked"));
        assertThatThrownBy(() -> provider.generateImage(PROMPT)).isInstanceOfSatisfying(AiProviderErrorException.class,
                error -> assertThat(error.reason()).isEqualTo("no_image"));
        assertThatThrownBy(() -> provider.generateImage(PROMPT)).isInstanceOfSatisfying(AiProviderErrorException.class,
                error -> assertThat(error.reason()).isEqualTo("no_image"));
        assertThatThrownBy(() -> provider.generateImage(PROMPT)).isInstanceOfSatisfying(AiProviderErrorException.class,
                error -> assertThat(error.reason()).isEqualTo("image_bad_base64"));
        assertThatThrownBy(() -> provider.generateImage(PROMPT)).isInstanceOfSatisfying(AiProviderErrorException.class,
                error -> assertThat(error.reason()).isEqualTo("image_bad_base64"));
    }

    @Test
    void lineWrappedBase64IsDecodedAndOversizedBase64IsRejectedBeforeDecoding() {
        // JSON-escaped CRLF, as a MIME-style encoder would wrap it.
        String wrapped = PNG_BASE64.substring(0, 8) + "\\r\\n" + PNG_BASE64.substring(8);
        responses.add(new Canned(200, imageResponse("STOP", inline("image/png", wrapped)), 0));
        responses.add(new Canned(200, imageResponse("STOP", inline("image/png", PNG_BASE64)), 0));
        responses.add(new Canned(200, imageResponse("STOP", inline("image/png", PNG_BASE64)), 0));

        assertThat(provider().generateImage(PROMPT).bytes()).isEqualTo(PNG);
        // Exactly the cap is accepted; one byte under it, the 16 base64 chars cannot fit and are never decoded.
        assertThat(provider("image-model", "v1beta", Duration.ofSeconds(5), null, Duration.ofSeconds(5),
                DataSize.ofBytes(PNG.length)).generateImage(PROMPT).bytes()).isEqualTo(PNG);
        assertThatThrownBy(() -> provider("image-model", "v1beta", Duration.ofSeconds(5), null,
                Duration.ofSeconds(5), DataSize.ofBytes(PNG.length / 2)).generateImage(PROMPT))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("image_too_large"));
    }

    @Test
    void classificationHasItsOwnShortReadTimeout() {
        responses.add(new Canned(200, imageResponse("STOP", "{\"text\":\"IMAGE\"}"), 1500));

        long started = System.nanoTime();
        assertThatThrownBy(() -> provider("image-model", "v1beta", Duration.ofSeconds(5), "intent-model",
                Duration.ofMillis(300), DataSize.ofMegabytes(8)).classifyIntent("i", PROMPT))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("timeout"));
        assertThat((System.nanoTime() - started) / 1_000_000).isLessThan(1_400L);
        assertThat(seen).hasSize(1);
        assertThat(sleeps).isEmpty();
    }

    @Test
    void oneRetryOn5xxWithTheConfiguredBackoffAndNoRealSleep() {
        responses.add(new Canned(503, "{\"error\":{\"code\":503}}", 0));
        responses.add(new Canned(200, imageResponse("STOP", inline("image/png", PNG_BASE64)), 0));

        assertThat(provider().generateImage(PROMPT).bytes()).isEqualTo(PNG);

        assertThat(seen).hasSize(2);
        assertThat(sleeps).containsExactly(Duration.ofMillis(500));
    }

    @Test
    void twoServerErrorsAreAnError() {
        responses.add(new Canned(500, "{}", 0));
        responses.add(new Canned(500, "{}", 0));

        assertThatThrownBy(() -> provider().generateImage(PROMPT)).isInstanceOf(AiProviderErrorException.class);
        assertThat(seen).hasSize(2);
    }

    @Test
    void status429IsBusyAnd4xxIsAnErrorNeitherRetried() {
        responses.add(new Canned(429, GeminiFixtures.read("error-429-retry-delay.json"), 0));
        responses.add(new Canned(400, GeminiFixtures.read("error-400-bad-key.json"), 0));
        GeminiProvider provider = provider();

        assertThatThrownBy(() -> provider.generateImage(PROMPT)).isInstanceOfSatisfying(AiProviderBusyException.class,
                busy -> assertThat(busy.retryAfterSeconds()).isEqualTo(17));
        assertThatThrownBy(() -> provider.generateImage(PROMPT)).isInstanceOf(AiProviderErrorException.class);
        assertThat(seen).hasSize(2);
        assertThat(sleeps).isEmpty();
    }

    @Test
    void imageTimeoutIsItsOwnAndNotRetried() {
        responses.add(new Canned(200, imageResponse("STOP", inline("image/png", PNG_BASE64)), 1500));

        assertThatThrownBy(() -> provider("image-model", "v1beta", Duration.ofMillis(300), null)
                .generateImage(PROMPT)).isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("timeout"));
        assertThat(seen).hasSize(1);
    }

    @Test
    void connectionFailureIsNotRetriedForImages() {
        GeminiProvider provider = provider();
        server.stop(0);

        assertThatThrownBy(() -> provider.generateImage(PROMPT))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("connection_failure"));
        assertThat(sleeps).isEmpty();
    }

    @Test
    void blankOrTodoImageModelNeverCallsOut() {
        assertThatThrownBy(() -> provider("", "v1beta", Duration.ofSeconds(1), null).generateImage(PROMPT))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("not_configured"));
        assertThatThrownBy(() -> provider("TODO-confirm", "v1beta", Duration.ofSeconds(1), null)
                .generateImage(PROMPT)).isInstanceOf(AiProviderErrorException.class);
        assertThat(seen).isEmpty();
    }

    @Test
    void classificationSendsAStructuredEnumRequestAndReturnsTheLabel() {
        responses.add(new Canned(200, imageResponse("STOP", "{\"text\":\"{\\\"intent\\\":\\\"IMAGE\\\"}\"}"), 0));

        assertThat(provider().classifyIntent("instruction", PROMPT)).isEqualTo("IMAGE");

        Seen request = seen.get(0);
        assertThat(request.path()).isEqualTo("/v1beta/models/intent-model:generateContent");
        assertThat(request.body().at("/systemInstruction/parts/0/text").asText()).isEqualTo("instruction");
        assertThat(request.body().at("/contents").size()).isEqualTo(1);
        assertThat(request.body().at("/contents/0/parts/0/text").asText()).isEqualTo(PROMPT);
        JsonNode config = request.body().at("/generationConfig");
        assertThat(config.at("/maxOutputTokens").asInt()).isEqualTo(256);
        assertThat(config.at("/responseMimeType").asText()).isEqualTo("application/json");
        assertThat(config.at("/responseJsonSchema/properties/intent/enum").toString())
                .isEqualTo("[\"TEXT\",\"IMAGE\"]");
    }

    @Test
    void classificationReturnsPlainTextAsIsAndFallsBackToTheChatModel() {
        responses.add(new Canned(200, imageResponse("STOP", "{\"text\":\" text \"}"), 0));

        assertThat(provider("image-model", "v1beta", Duration.ofSeconds(5), "").classifyIntent("i", PROMPT))
                .isEqualTo("text");
        assertThat(seen.get(0).path()).isEqualTo("/v1beta/models/chat-model:generateContent");
    }

    @Test
    void classificationIsNeverRetried(CapturedOutput output) {
        responses.add(new Canned(500, "{\"error\":{\"code\":500,\"message\":\"echo " + PROMPT + "\"}}", 0));

        assertThatThrownBy(() -> provider().classifyIntent("i", PROMPT)).isInstanceOf(AiProviderErrorException.class)
                .satisfies(ex -> assertThat(ex.getMessage()).doesNotContain(PROMPT));
        assertThat(seen).hasSize(1);
        assertThat(sleeps).isEmpty();
        assertThat(output.getAll()).doesNotContain(PROMPT).doesNotContain(KEY);
    }

    @Test
    void neverLogsPromptKeyOrImageData(CapturedOutput output) {
        responses.add(new Canned(500, "{\"error\":{\"code\":500,\"message\":\"echo " + PROMPT + "\"}}", 0));
        responses.add(new Canned(200, imageResponse("STOP", inline("image/png", PNG_BASE64)), 0));

        provider().generateImage(PROMPT);

        assertThat(output.getAll()).contains("Gemini image attempt 1 failed");
        assertThat(output.getAll()).doesNotContain(PROMPT).doesNotContain(KEY).doesNotContain(PNG_BASE64);
    }
}

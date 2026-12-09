package com.omar.voxa.ai;

import com.fasterxml.jackson.core.JsonProcessingException;
import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import io.netty.channel.ChannelOption;
import java.io.IOException;
import java.net.SocketTimeoutException;
import java.net.http.HttpClient;
import java.net.http.HttpTimeoutException;
import java.time.Duration;
import java.util.Iterator;
import java.util.List;
import java.util.Optional;
import java.util.concurrent.TimeoutException;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.function.Consumer;
import java.util.stream.Stream;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.ParameterizedTypeReference;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.http.client.reactive.ReactorClientHttpConnector;
import org.springframework.http.codec.ServerSentEvent;
import org.springframework.stereotype.Component;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;
import org.springframework.web.reactive.function.client.WebClient;
import org.springframework.web.reactive.function.client.WebClientRequestException;
import org.springframework.web.reactive.function.client.WebClientResponseException;
import reactor.core.Exceptions;
import reactor.core.publisher.Flux;

/**
 * Gemini {@code generateContent}, not streamed. Stage 7 adds {@link #generateImage} (own 60 s read timeout, one retry
 * on 5xx only, inline base64 decoded here and validated by the caller) and {@link #classifyIntent} (structured-output
 * enum, chat timeout, no retry). Image bytes and prompts are never logged.
 *
 * <p>The key goes only in the {@code x-goog-api-key} header: never in
 * the URL, logs or exceptions. Prompts and replies are never logged. One retry after {@code retry-backoff}
 * (500 ms) on 5xx or a connection failure; never on a timeout, 4xx or 429. Worst case about 5 s connect +
 * 30 s read, twice, plus the backoff (documented as ~61 s).
 *
 * <p>Endpoint {@code POST {base}/{api-version}/models/{model}:generateContent} ({@code v1beta} by default; {@code v1}
 * is configurable, research 007 section 1) and the header auth are from the official
 * docs (factory/004-voxa-chat/research/gemini-api.md section 1). Only HTTP 429 maps to AI_PROVIDER_BUSY (402
 * RESOURCE_EXHAUSTED is depleted credit: "don't retry", so it is AI_PROVIDER_ERROR).
 *
 * <p>Streaming ({@link #stream}) uses {@code :streamGenerateContent?alt=sse} over WebClient / Reactor Netty
 * (factory/006-voxa-streaming/research/gemini-streaming.md section 2, option B): the RestClient's JDK read timeout
 * is a whole-body deadline and would cut a stream after 30 s. Here {@code chat-timeout} is the longest gap between
 * two chunks (and before the first), and the caller enforces the overall stream deadline. Same key header, same
 * busy/error classification and the same one retry, but only while no delta has been delivered. Chunks are read
 * on the calling thread ({@code toStream}), so {@code onDelta} never runs on a Netty event loop.
 */
@Component
public class GeminiProvider implements AiProvider {

    private static final Logger log = LoggerFactory.getLogger(GeminiProvider.class);

    private final AiProperties properties;
    private final GeminiMapper mapper;
    private final ObjectMapper objectMapper;
    private static final ParameterizedTypeReference<ServerSentEvent<String>> SSE_TYPE =
            new ParameterizedTypeReference<>() {
            };

    /** Chunks buffered ahead of the reader. Small: the reader is the client's own pace. */
    private static final int STREAM_PREFETCH = 4;


    private final RestClient restClient;
    /** Same client setup with the image read timeout (60 s by default, spec 007 AC17). */
    private final RestClient imageRestClient;
    /** The classifier: its own short read timeout (voxa.gemini.intent-timeout). */
    private final RestClient intentRestClient;
    private final WebClient webClient;
    private final Sleeper sleeper;
    private final AtomicBoolean warnedUnconfigured = new AtomicBoolean();
    private final AtomicBoolean warnedImageUnconfigured = new AtomicBoolean();

    /** The retry backoff. Injectable so tests never really sleep. */
    @FunctionalInterface
    interface Sleeper {
        void sleep(Duration duration) throws InterruptedException;
    }

    @org.springframework.beans.factory.annotation.Autowired
    public GeminiProvider(AiProperties properties, ObjectMapper objectMapper, RestClient.Builder builder,
            WebClient.Builder webClientBuilder) {
        this(properties, objectMapper, builder, webClientBuilder, duration -> Thread.sleep(duration.toMillis()));
    }

    GeminiProvider(AiProperties properties, ObjectMapper objectMapper, RestClient.Builder builder,
            WebClient.Builder webClientBuilder, Sleeper sleeper) {
        this.properties = properties;
        this.sleeper = sleeper;
        this.objectMapper = objectMapper;
        this.mapper = new GeminiMapper(objectMapper);
        HttpClient httpClient = HttpClient.newBuilder()
                .connectTimeout(properties.connectTimeout())
                .build();
        JdkClientHttpRequestFactory requestFactory = new JdkClientHttpRequestFactory(httpClient);
        requestFactory.setReadTimeout(properties.chatTimeout());
        this.restClient = builder.clone()
                .baseUrl(properties.baseUrl())
                .requestFactory(requestFactory)
                .build();
        JdkClientHttpRequestFactory imageRequestFactory = new JdkClientHttpRequestFactory(httpClient);
        imageRequestFactory.setReadTimeout(properties.imageTimeout());
        this.imageRestClient = builder.clone()
                .baseUrl(properties.baseUrl())
                .requestFactory(imageRequestFactory)
                .build();
        JdkClientHttpRequestFactory intentRequestFactory = new JdkClientHttpRequestFactory(httpClient);
        intentRequestFactory.setReadTimeout(properties.intentTimeout());
        this.intentRestClient = builder.clone()
                .baseUrl(properties.baseUrl())
                .requestFactory(intentRequestFactory)
                .build();
        // No responseTimeout: its semantics were not verified (research section 2); Flux.timeout is the idle timeout.
        reactor.netty.http.client.HttpClient nettyClient = reactor.netty.http.client.HttpClient.create()
                .option(ChannelOption.CONNECT_TIMEOUT_MILLIS, (int) properties.connectTimeout().toMillis());
        this.webClient = webClientBuilder.clone()
                .baseUrl(properties.baseUrl())
                .clientConnector(new ReactorClientHttpConnector(nettyClient))
                .build();
    }

    private void requireConfigured() {
        if (!properties.configured()) {
            if (warnedUnconfigured.compareAndSet(false, true)) {
                log.warn("Gemini is not configured (GEMINI_API_KEY / GEMINI_CHAT_MODEL); chat answers "
                        + "AI_PROVIDER_ERROR");
            }
            throw new AiProviderErrorException("not_configured");
        }
    }

    @Override
    public String chat(String systemPrompt, List<AiMessage> history) {
        requireConfigured();
        JsonNode body = mapper.toRequest(systemPrompt, history, properties.maxOutputTokens());
        try {
            return mapper.fromResponse(call(body));
        } catch (RetryableException first) {
            log.info("Gemini attempt 1 failed ({}); retrying once", first.label);
            sleep(properties.retryBackoff());
            try {
                return mapper.fromResponse(call(body));
            } catch (RetryableException second) {
                throw new AiProviderErrorException(second.label);
            }
        }
    }

    @Override
    public String stream(String systemPrompt, List<AiMessage> history, Consumer<String> onDelta) {
        requireConfigured();
        byte[] body;
        try {
            // Serialized here, not by a WebClient encoder: the JSON encoders log the value at DEBUG.
            body = objectMapper.writeValueAsBytes(
                    mapper.toRequest(systemPrompt, history, properties.maxOutputTokens()));
        } catch (JsonProcessingException ex) {
            throw new AiProviderErrorException("request_not_serializable");
        }
        try {
            return streamOnce(body, onDelta);
        } catch (RetryableException first) {
            log.info("Gemini stream attempt 1 failed ({}); retrying once", first.label);
            sleep(properties.retryBackoff());
            try {
                return streamOnce(body, onDelta);
            } catch (RetryableException second) {
                throw new AiProviderErrorException(second.label);
            }
        }
    }

    /** @throws RetryableException only while no delta has been delivered */
    private String streamOnce(byte[] body, Consumer<String> onDelta) {
        Flux<ServerSentEvent<String>> events = webClient.post()
                .uri("/{version}/models/{model}:streamGenerateContent?alt=sse", properties.apiVersion(),
                        properties.chatModel())
                .header("x-goog-api-key", properties.apiKey())
                .contentType(MediaType.APPLICATION_JSON)
                .accept(MediaType.TEXT_EVENT_STREAM)
                .bodyValue(body)
                .retrieve()
                .bodyToFlux(SSE_TYPE)
                // Idle timeout: before the first chunk and between any two chunks.
                .timeout(properties.chatTimeout());
        StringBuilder reply = new StringBuilder();
        boolean delivered = false;
        // Closing the stream cancels the subscription, which closes the upstream connection.
        try (Stream<ServerSentEvent<String>> stream = events.toStream(STREAM_PREFETCH)) {
            Iterator<ServerSentEvent<String>> iterator = stream.iterator();
            while (iterator.hasNext()) {
                String data = iterator.next().data();
                if (data == null || data.isBlank()) {
                    continue;
                }
                GeminiMapper.StreamChunk chunk = mapper.fromStreamChunk(parseChunk(data));
                if (chunk.isError()) {
                    throw errorChunk(chunk.errorCode(), delivered);
                }
                if (chunk.text().isEmpty()) {
                    continue;
                }
                reply.append(chunk.text());
                delivered = true;
                try {
                    onDelta.accept(chunk.text());
                } catch (RuntimeException ex) {
                    throw new DeltaConsumerException(ex);
                }
            }
        } catch (DeltaConsumerException ex) {
            throw ex.consumerFailure;
        } catch (AiProviderException | RetryableException ex) {
            throw ex;
        } catch (RuntimeException ex) {
            throw mapStreamFailure(ex, delivered);
        }
        String text = reply.toString().strip();
        if (text.isEmpty()) {
            throw new AiProviderErrorException("empty_reply");
        }
        return text;
    }

    private JsonNode parseChunk(String data) {
        try {
            return objectMapper.readTree(data);
        } catch (IOException ex) {
            throw new AiProviderErrorException("malformed_response");
        }
    }

    /** A {@code {"error":...}} data chunk (research section 1): 429 is busy; 5xx is retried only before any delta. */
    private static RuntimeException errorChunk(int code, boolean delivered) {
        if (code == 429) {
            return new AiProviderBusyException(null);
        }
        if (code >= 500 && !delivered) {
            return new RetryableException("stream_error_" + code);
        }
        return new AiProviderErrorException("stream_error_" + code);
    }

    private RuntimeException mapStreamFailure(RuntimeException ex, boolean delivered) {
        Throwable cause = Exceptions.unwrap(ex);
        if (cause instanceof WebClientResponseException status) {
            HttpHeaders headers = status.getHeaders();
            return mapStatus(status.getStatusCode().value(), status.getResponseBodyAsByteArray(),
                    headers == null ? null : headers.getFirst(HttpHeaders.RETRY_AFTER));
        }
        if (cause instanceof TimeoutException) {
            return new AiProviderErrorException("timeout");
        }
        if (cause instanceof InterruptedException || Thread.currentThread().isInterrupted()) {
            Thread.currentThread().interrupt();
            return new AiProviderErrorException("cancelled");
        }
        if (cause instanceof WebClientRequestException) {
            return delivered ? new AiProviderErrorException("connection_failure")
                    : new RetryableException("connection_failure");
        }
        // Connection dropped mid-body, undecodable SSE, ...
        return new AiProviderErrorException(delivered ? "stream_broken" : "malformed_response");
    }

    @Override
    public GeneratedImage generateImage(String prompt) {
        if (!properties.imageConfigured()) {
            if (warnedImageUnconfigured.compareAndSet(false, true)) {
                log.warn("Gemini images are not configured (GEMINI_API_KEY / GEMINI_IMAGE_MODEL); image requests "
                        + "answer AI_PROVIDER_ERROR");
            }
            throw new AiProviderErrorException("not_configured");
        }
        JsonNode body = mapper.toImageRequest(prompt, properties.imageAspectRatio(), properties.imageSize());
        JsonNode response;
        try {
            response = call(imageRestClient, properties.imageModel(), body);
        } catch (RetryableException first) {
            if (!first.label.startsWith("http_5")) {
                // Only a 5xx is retried for images: a dropped connection may already have been billed.
                throw new AiProviderErrorException(first.label);
            }
            log.info("Gemini image attempt 1 failed ({}); retrying once", first.label);
            sleep(properties.retryBackoff());
            try {
                response = call(imageRestClient, properties.imageModel(), body);
            } catch (RetryableException second) {
                throw new AiProviderErrorException(second.label);
            }
        }
        GeminiMapper.InlineImage image = mapper.fromImageResponse(response);
        if (image.base64().length() > maxBase64Chars(properties.maxImageBytes().toBytes())) {
            // Before decoding: an oversized payload is never copied again (security LOW 2, round 1).
            throw new AiProviderErrorException("image_too_large");
        }
        byte[] bytes;
        try {
            // The MIME decoder skips line breaks itself: no stripped copy of a multi-MB string.
            bytes = java.util.Base64.getMimeDecoder().decode(image.base64());
        } catch (IllegalArgumentException ex) {
            throw new AiProviderErrorException("image_bad_base64");
        }
        if (bytes.length == 0) {
            throw new AiProviderErrorException("image_bad_base64");
        }
        return new GeneratedImage(bytes, image.mimeType());
    }

    /** The longest base64 text that can decode to {@code maxBytes}, with room for MIME line breaks (CRLF per 76). */
    static long maxBase64Chars(long maxBytes) {
        long chars = (maxBytes + 2) / 3 * 4;
        return chars + (chars / 76 + 1) * 2;
    }

    @Override
    public String classifyIntent(String instruction, String userMessage) {
        if (!properties.intentConfigured()) {
            throw new AiProviderErrorException("not_configured");
        }
        JsonNode body = mapper.toIntentRequest(instruction, userMessage, properties.intentMaxOutputTokens());
        try {
            return mapper.intentLabel(call(intentRestClient, properties.effectiveIntentModel(), body));
        } catch (RetryableException ex) {
            // No retry: the caller falls back to text.
            throw new AiProviderErrorException(ex.label);
        }
    }

    private JsonNode call(JsonNode body) {
        return call(restClient, properties.chatModel(), body);
    }

    private JsonNode call(RestClient client, String model, JsonNode body) {
        try {
            JsonNode response = client.post()
                    .uri("/{version}/models/{model}:generateContent", properties.apiVersion(), model)
                    .header("x-goog-api-key", properties.apiKey())
                    .contentType(MediaType.APPLICATION_JSON)
                    .accept(MediaType.APPLICATION_JSON)
                    .body(body)
                    .retrieve()
                    .body(JsonNode.class);
            if (response == null) {
                throw new AiProviderErrorException("empty_body");
            }
            return response;
        } catch (RestClientResponseException ex) {
            throw mapStatus(ex);
        } catch (ResourceAccessException ex) {
            if (isTimeout(ex)) {
                throw new AiProviderErrorException("timeout");
            }
            throw new RetryableException("connection_failure");
        } catch (org.springframework.web.client.RestClientException ex) {
            // Unreadable / malformed body.
            throw new AiProviderErrorException("malformed_response");
        }
    }

    private RuntimeException mapStatus(RestClientResponseException ex) {
        return mapStatus(ex.getStatusCode().value(), ex.getResponseBodyAsByteArray(),
                ex.getResponseHeaders() == null ? null : ex.getResponseHeaders().getFirst(HttpHeaders.RETRY_AFTER));
    }

    /** Shared by chat and stream: a non-2xx status arrives before any body chunk (research section 1). */
    private RuntimeException mapStatus(int status, byte[] body, String retryAfterHeader) {
        if (status == 429) {
            Optional<Duration> hint = mapper.retryDelay(parse(body));
            if (hint.isEmpty()) {
                hint = retryAfterHeader(retryAfterHeader);
            }
            // No hint: the default Retry-After header, but no client hint (spec 006 AC11).
            return new AiProviderBusyException(hint.orElse(null));
        }
        if (status >= 500 && status <= 599) {
            return new RetryableException("http_" + status);
        }
        return new AiProviderErrorException("http_" + status);
    }

    private JsonNode parse(byte[] bytes) {
        if (bytes == null || bytes.length == 0) {
            return null;
        }
        try {
            return objectMapper.readTree(bytes);
        } catch (IOException ex) {
            return null;
        }
    }

    private static Optional<Duration> retryAfterHeader(String value) {
        if (value != null && value.strip().matches("\\d{1,6}")) {
            return Optional.of(Duration.ofSeconds(Long.parseLong(value.strip())));
        }
        return Optional.empty();
    }

    private static boolean isTimeout(Throwable ex) {
        for (Throwable t = ex; t != null; t = t.getCause()) {
            if (t instanceof HttpTimeoutException || t instanceof SocketTimeoutException) {
                return !(t instanceof java.net.http.HttpConnectTimeoutException);
            }
        }
        return false;
    }

    private void sleep(Duration backoff) {
        try {
            sleeper.sleep(backoff);
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
            throw new AiProviderErrorException("interrupted");
        }
    }

    /** Internal: carries an exception thrown by the caller's {@code onDelta} past the reactive error mapping. */
    private static final class DeltaConsumerException extends RuntimeException {
        private final RuntimeException consumerFailure;

        DeltaConsumerException(RuntimeException consumerFailure) {
            super(null, null, false, false);
            this.consumerFailure = consumerFailure;
        }
    }

    /** Internal: a failure worth one retry (5xx, connection failure). Never escapes this class. */
    private static final class RetryableException extends RuntimeException {
        private final String label;

        RetryableException(String label) {
            super(label, null, false, false);
            this.label = label;
        }
    }
}

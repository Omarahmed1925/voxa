package com.omar.voxa.ai;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.net.SocketTimeoutException;
import java.net.http.HttpClient;
import java.net.http.HttpTimeoutException;
import java.time.Duration;
import java.util.List;
import java.util.Optional;
import java.util.concurrent.atomic.AtomicBoolean;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.http.HttpStatusCode;
import org.springframework.http.MediaType;
import org.springframework.http.client.JdkClientHttpRequestFactory;
import org.springframework.stereotype.Component;
import org.springframework.web.client.ResourceAccessException;
import org.springframework.web.client.RestClient;
import org.springframework.web.client.RestClientResponseException;

/**
 * Gemini {@code generateContent}, not streamed. The key goes only in the {@code x-goog-api-key} header: never in
 * the URL, logs or exceptions. Prompts and replies are never logged. One retry after {@code retry-backoff}
 * (500 ms) on 5xx or a connection failure; never on a timeout, 4xx or 429. Worst case about 5 s connect +
 * 30 s read, twice, plus the backoff (documented as ~61 s).
 *
 * <p>Endpoint {@code POST {base}/v1beta/models/{model}:generateContent} and the header auth are from the official
 * docs (factory/004-voxa-chat/research/gemini-api.md section 1). Only HTTP 429 maps to AI_PROVIDER_BUSY (402
 * RESOURCE_EXHAUSTED is depleted credit: "don't retry", so it is AI_PROVIDER_ERROR).
 */
@Component
public class GeminiProvider implements AiProvider {

    private static final Logger log = LoggerFactory.getLogger(GeminiProvider.class);

    private final AiProperties properties;
    private final GeminiMapper mapper;
    private final ObjectMapper objectMapper;
    private final RestClient restClient;
    private final AtomicBoolean warnedUnconfigured = new AtomicBoolean();

    public GeminiProvider(AiProperties properties, ObjectMapper objectMapper, RestClient.Builder builder) {
        this.properties = properties;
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
    }

    @Override
    public String chat(String systemPrompt, List<AiMessage> history) {
        if (!properties.configured()) {
            if (warnedUnconfigured.compareAndSet(false, true)) {
                log.warn("Gemini is not configured (GEMINI_API_KEY / GEMINI_CHAT_MODEL); chat answers "
                        + "AI_PROVIDER_ERROR");
            }
            throw new AiProviderErrorException("not_configured");
        }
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

    private JsonNode call(JsonNode body) {
        try {
            JsonNode response = restClient.post()
                    .uri("/v1beta/models/{model}:generateContent", properties.chatModel())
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
        HttpStatusCode status = ex.getStatusCode();
        JsonNode errorBody = parse(ex.getResponseBodyAsByteArray());
        if (status.value() == 429) {
            Optional<Duration> hint = mapper.retryDelay(errorBody);
            if (hint.isEmpty()) {
                hint = retryAfterHeader(ex);
            }
            return new AiProviderBusyException(hint.orElse(AiProviderBusyException.DEFAULT_RETRY_AFTER));
        }
        if (status.is5xxServerError()) {
            return new RetryableException("http_" + status.value());
        }
        return new AiProviderErrorException("http_" + status.value());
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

    private static Optional<Duration> retryAfterHeader(RestClientResponseException ex) {
        String value = ex.getResponseHeaders() == null ? null : ex.getResponseHeaders().getFirst("Retry-After");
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

    private static void sleep(Duration backoff) {
        try {
            Thread.sleep(backoff.toMillis());
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
            throw new AiProviderErrorException("interrupted");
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

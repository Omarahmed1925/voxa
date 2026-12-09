package com.omar.voxa.message;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * {@code voxa.chat.stream.*} (spec 006 AC8, AC9).
 *
 * @param deadline      the longest a whole stream may take; then {@code error} AI_PROVIDER_ERROR and the provider call
 *                      is cancelled. The provider's {@code chat-timeout} bounds each gap between chunks.
 * @param heartbeat     interval of the {@code :} comment frames that keep proxies open and detect a gone client
 *                      while the provider is silent (research 006 section 4: "every 15 seconds or so")
 * @param maxConcurrent streams running at once (one platform thread each, no queue); one more answers 503
 *                      AI_PROVIDER_BUSY before streaming. Also the number of paid image turns running at once.
 * @param imageDeadline the deadline of a streamed turn once it is an image turn (spec 007): classification (capped by
 *                      {@code voxa.gemini.intent-timeout}) + an image call + backoff + one retry fit inside it
 */
@ConfigurationProperties("voxa.chat.stream")
public record ChatStreamProperties(
        @DefaultValue("PT120S") Duration deadline,
        @DefaultValue("PT15S") Duration heartbeat,
        @DefaultValue("32") int maxConcurrent,
        @DefaultValue("PT180S") Duration imageDeadline) {

    public ChatStreamProperties {
        imageDeadline = imageDeadline == null ? Duration.ofSeconds(180) : imageDeadline;
    }

    /** Margin of the servlet async (SSE) timeout over the deadline: the store transaction and the done event. */
    static final Duration SSE_TIMEOUT_MARGIN = Duration.ofSeconds(30);

    /** The explicit server-side SSE timeout: never the container default, never unlimited. */
    public Duration sseTimeout() {
        return deadline.plus(SSE_TIMEOUT_MARGIN);
    }

    /** The SSE timeout of an {@code /assist/stream} turn, which may become an image turn. */
    public Duration assistSseTimeout() {
        return (imageDeadline.compareTo(deadline) > 0 ? imageDeadline : deadline).plus(SSE_TIMEOUT_MARGIN);
    }
}

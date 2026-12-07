package com.omar.voxa.ai;

import com.omar.voxa.common.error.ErrorCode;
import java.time.Duration;

/** Rate limited or overloaded (Gemini 429 / RESOURCE_EXHAUSTED). Answered 503 with {@code Retry-After}. */
public final class AiProviderBusyException extends AiProviderException {

    public static final Duration DEFAULT_RETRY_AFTER = Duration.ofSeconds(30);

    private final Duration retryAfter;

    public AiProviderBusyException(Duration retryAfter) {
        super(ErrorCode.AI_PROVIDER_BUSY);
        this.retryAfter = retryAfter == null || retryAfter.isNegative() || retryAfter.isZero()
                ? DEFAULT_RETRY_AFTER : retryAfter;
    }

    /** Whole seconds, at least 1. */
    public long retryAfterSeconds() {
        return Math.max(1, (retryAfter.toMillis() + 999) / 1000);
    }
}

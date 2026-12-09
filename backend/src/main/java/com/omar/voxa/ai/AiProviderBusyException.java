package com.omar.voxa.ai;

import com.omar.voxa.common.error.ErrorCode;
import java.time.Duration;
import java.util.OptionalLong;

/** Rate limited or overloaded (Gemini 429 / RESOURCE_EXHAUSTED). Answered 503 with {@code Retry-After}. */
public final class AiProviderBusyException extends AiProviderException {

    public static final Duration DEFAULT_RETRY_AFTER = Duration.ofSeconds(30);

    /** Bounds of the {@code retryAfterSeconds} hint in error bodies and stream events (spec 006 AC11). */
    static final long HINT_MIN_SECONDS = 1;
    static final long HINT_MAX_SECONDS = 60;

    private final Duration retryAfter;
    private final boolean hinted;

    /** @param retryAfter the upstream's hint, or {@code null} (then {@link #DEFAULT_RETRY_AFTER}, not a hint) */
    public AiProviderBusyException(Duration retryAfter) {
        super(ErrorCode.AI_PROVIDER_BUSY);
        this.hinted = retryAfter != null && !retryAfter.isNegative() && !retryAfter.isZero();
        this.retryAfter = hinted ? retryAfter : DEFAULT_RETRY_AFTER;
    }

    /** Whole seconds, at least 1 (the {@code Retry-After} header). */
    public long retryAfterSeconds() {
        return Math.max(1, (retryAfter.toMillis() + 999) / 1000);
    }

    /**
     * The best-effort hint for clients ({@code retryAfterSeconds}), clamped to 1..60, present only when the
     * upstream (or the server's own saturation check) supplied one.
     */
    public OptionalLong hintSeconds() {
        if (!hinted) {
            return OptionalLong.empty();
        }
        return OptionalLong.of(Math.min(HINT_MAX_SECONDS, Math.max(HINT_MIN_SECONDS, retryAfterSeconds())));
    }

    @Override
    public OptionalLong retryAfterHeaderSeconds() {
        return OptionalLong.of(retryAfterSeconds());
    }

    @Override
    public OptionalLong retryAfterBodySeconds() {
        return hintSeconds();
    }
}

package com.omar.voxa.common.error;

import java.time.Duration;
import java.util.OptionalLong;

/** A 429 of our own limits: {@code Retry-After} and {@code retryAfterSeconds} carry the same whole seconds (>= 1). */
public abstract class LimitException extends ApiException {

    private final long retryAfterSeconds;

    protected LimitException(ErrorCode errorCode, Duration retryAfter) {
        super(errorCode);
        this.retryAfterSeconds = seconds(retryAfter);
    }

    /** Whole seconds rounded up, at least 1. */
    public static long seconds(Duration duration) {
        if (duration == null || duration.isNegative() || duration.isZero()) {
            return 1;
        }
        return Math.max(1, (duration.toMillis() + 999) / 1000);
    }

    public long retryAfterSeconds() {
        return retryAfterSeconds;
    }

    @Override
    public OptionalLong retryAfterHeaderSeconds() {
        return OptionalLong.of(retryAfterSeconds);
    }

    @Override
    public OptionalLong retryAfterBodySeconds() {
        return OptionalLong.of(retryAfterSeconds);
    }
}

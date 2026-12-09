package com.omar.voxa.common.error;

import java.time.Duration;
import java.time.Instant;

/** 429 DAILY_LIMIT_REACHED: before any AI call, storage write or message write. */
public class DailyLimitReachedException extends LimitException {

    private final String kind;
    private final Instant resetsAt;

    /**
     * @param kind     CHAT or IMAGE
     * @param now      the server clock's now
     * @param resetsAt the next 00:00 UTC
     */
    public DailyLimitReachedException(String kind, Instant now, Instant resetsAt) {
        super(ErrorCode.DAILY_LIMIT_REACHED, Duration.between(now, resetsAt));
        this.kind = kind;
        this.resetsAt = resetsAt;
    }

    @Override
    public Instant resetsAt() {
        return resetsAt;
    }

    @Override
    public String kind() {
        return kind;
    }
}

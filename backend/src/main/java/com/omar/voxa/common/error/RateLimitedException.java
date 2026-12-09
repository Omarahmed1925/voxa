package com.omar.voxa.common.error;

import java.time.Duration;

/** 429 RATE_LIMITED: login, register or account deletion throttling. Never says whether the account exists. */
public class RateLimitedException extends LimitException {

    public RateLimitedException(Duration retryAfter) {
        super(ErrorCode.RATE_LIMITED, retryAfter);
    }
}

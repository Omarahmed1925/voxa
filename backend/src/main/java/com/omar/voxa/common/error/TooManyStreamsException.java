package com.omar.voxa.common.error;

import java.time.Duration;

/** 429 TOO_MANY_STREAMS: the user already has the maximum number of streams running (before anything streams). */
public class TooManyStreamsException extends LimitException {

    public static final Duration RETRY_AFTER = Duration.ofSeconds(3);

    public TooManyStreamsException() {
        super(ErrorCode.TOO_MANY_STREAMS, RETRY_AFTER);
    }
}

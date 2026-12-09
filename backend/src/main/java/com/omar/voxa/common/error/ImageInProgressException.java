package com.omar.voxa.common.error;

import java.time.Duration;

/** 429 IMAGE_IN_PROGRESS: another paid image turn of this user is still running (no second image is paid for). */
public class ImageInProgressException extends LimitException {

    public static final Duration RETRY_AFTER = Duration.ofSeconds(5);

    public ImageInProgressException() {
        super(ErrorCode.IMAGE_IN_PROGRESS, RETRY_AFTER);
    }
}

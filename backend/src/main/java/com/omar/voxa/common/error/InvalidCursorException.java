package com.omar.voxa.common.error;

/** {@code before} is not a message of this conversation (unknown or foreign): 400 VALIDATION_ERROR. */
public class InvalidCursorException extends ApiException {

    public InvalidCursorException() {
        super(ErrorCode.VALIDATION_ERROR);
    }
}

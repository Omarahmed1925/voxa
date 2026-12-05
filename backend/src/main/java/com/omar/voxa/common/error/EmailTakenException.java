package com.omar.voxa.common.error;

public class EmailTakenException extends ApiException {

    public EmailTakenException() {
        super(ErrorCode.EMAIL_TAKEN);
    }
}

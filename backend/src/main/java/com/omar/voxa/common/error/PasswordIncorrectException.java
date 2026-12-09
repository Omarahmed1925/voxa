package com.omar.voxa.common.error;

/** 403 PASSWORD_INCORRECT: a wrong password on a signed-in confirmation (account deletion). */
public class PasswordIncorrectException extends ApiException {

    public PasswordIncorrectException() {
        super(ErrorCode.PASSWORD_INCORRECT);
    }
}

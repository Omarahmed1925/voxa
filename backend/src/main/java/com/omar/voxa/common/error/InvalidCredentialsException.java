package com.omar.voxa.common.error;

/** Unknown email and wrong password both end here, so the response never reveals which one it was. */
public class InvalidCredentialsException extends ApiException {

    public InvalidCredentialsException() {
        super(ErrorCode.INVALID_CREDENTIALS);
    }
}

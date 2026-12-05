package com.omar.voxa.common.error;

/**
 * A failure with a known API error code. {@link GlobalExceptionHandler} turns it into the
 * {@code {code, message, timestamp}} body with the code's status. The client message always comes from
 * {@link ErrorCode}, never from the exception text.
 */
public abstract class ApiException extends RuntimeException {

    private final ErrorCode errorCode;
    private final String challengeDescription;

    protected ApiException(ErrorCode errorCode) {
        this(errorCode, null);
    }

    /**
     * @param challengeDescription RFC 6750 {@code error_description} for the {@code WWW-Authenticate} header,
     *                             or {@code null} when the 401 is not about a bearer token
     */
    protected ApiException(ErrorCode errorCode, String challengeDescription) {
        // No stack trace capture needed for expected, client-caused failures; the code says it all.
        super(errorCode.name(), null, false, false);
        this.errorCode = errorCode;
        this.challengeDescription = challengeDescription;
    }

    public ErrorCode errorCode() {
        return errorCode;
    }

    public String challengeDescription() {
        return challengeDescription;
    }
}

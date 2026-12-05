package com.omar.voxa.common.error;

/**
 * Builds the {@code WWW-Authenticate} value every 401 carries (RFC 6750 §3). Clients act on the JSON
 * {@code code}; this header exists for standards compliance.
 */
public final class AuthChallenge {

    public static final String REALM = "Bearer realm=\"voxa\"";

    private AuthChallenge() {
    }

    /** @param description an {@code error_description}, or {@code null} for a plain challenge */
    public static String header(ErrorCode code, String description) {
        boolean tokenProblem = code == ErrorCode.TOKEN_EXPIRED || code == ErrorCode.TOKEN_INVALID;
        if (!tokenProblem || description == null) {
            return REALM;
        }
        return REALM + ", error=\"invalid_token\", error_description=\"" + description + "\"";
    }
}

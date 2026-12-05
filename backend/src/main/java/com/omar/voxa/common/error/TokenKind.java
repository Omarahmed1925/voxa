package com.omar.voxa.common.error;

/** Which token a TOKEN_EXPIRED / TOKEN_INVALID refers to; only changes the RFC 6750 error_description. */
public enum TokenKind {
    ACCESS("access"),
    REFRESH("refresh");

    private final String label;

    TokenKind(String label) {
        this.label = label;
    }

    public String expiredDescription() {
        return "The " + label + " token expired";
    }

    public String invalidDescription() {
        return "The " + label + " token is invalid";
    }
}

package com.omar.voxa.common.error;

import org.springframework.http.HttpStatus;

/**
 * API error codes with their HTTP status and default message. Messages are written here, never copied
 * from exception text, so they are always safe to show to users.
 */
public enum ErrorCode {
    VALIDATION_ERROR(HttpStatus.BAD_REQUEST, "The request is malformed or invalid."),
    EMAIL_TAKEN(HttpStatus.CONFLICT, "An account with this email already exists."),
    INVALID_CREDENTIALS(HttpStatus.UNAUTHORIZED, "Email or password is incorrect."),
    TOKEN_EXPIRED(HttpStatus.UNAUTHORIZED, "The token has expired."),
    TOKEN_INVALID(HttpStatus.UNAUTHORIZED, "The token is invalid."),
    UNAUTHORIZED(HttpStatus.UNAUTHORIZED, "Authentication is required."),
    // Unused: ownership checks answer 404 CONVERSATION_NOT_FOUND so other users' ids are never confirmed.
    FORBIDDEN(HttpStatus.FORBIDDEN, "You do not have permission to access this resource."),
    CONVERSATION_NOT_FOUND(HttpStatus.NOT_FOUND, "Conversation not found."),
    // Sent with a Retry-After header (seconds).
    AI_PROVIDER_BUSY(HttpStatus.SERVICE_UNAVAILABLE, "The AI is busy, try again in a moment."),
    AI_PROVIDER_ERROR(HttpStatus.BAD_GATEWAY, "The assistant could not answer. Please try again."),
    // Stage 7: IMAGE_GENERATION_ENABLED is false. No Retry-After: it is a server setting, not a load condition.
    IMAGE_GENERATION_DISABLED(HttpStatus.SERVICE_UNAVAILABLE, "Image generation isn't available right now."),
    // Unknown, malformed, other users' and file-missing ids all look the same.
    IMAGE_NOT_FOUND(HttpStatus.NOT_FOUND, "Image not found.");

    private final HttpStatus status;
    private final String defaultMessage;

    ErrorCode(HttpStatus status, String defaultMessage) {
        this.status = status;
        this.defaultMessage = defaultMessage;
    }

    public HttpStatus status() {
        return status;
    }

    public String defaultMessage() {
        return defaultMessage;
    }
}

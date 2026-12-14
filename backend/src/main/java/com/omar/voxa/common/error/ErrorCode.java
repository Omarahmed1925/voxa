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
    IMAGE_NOT_FOUND(HttpStatus.NOT_FOUND, "Image not found."),
    // Stage 8. Every 429 sends Retry-After (seconds, at least 1) and retryAfterSeconds in the body.
    // The daily limit of this kind (body field kind: CHAT or IMAGE) is used up; resetsAt is the next 00:00 UTC.
    DAILY_LIMIT_REACHED(HttpStatus.TOO_MANY_REQUESTS, "Daily limit reached."),
    // Our own per-user cap on streams running at once, not the AI provider's: retry after a moment.
    TOO_MANY_STREAMS(HttpStatus.TOO_MANY_REQUESTS, "One reply at a time. Try again in a moment."),
    // Another image of this user is still being created (e.g. a retry sent while the first call runs).
    IMAGE_IN_PROGRESS(HttpStatus.TOO_MANY_REQUESTS, "An image is still being created. Try again in a moment."),
    // Login, register or account deletion throttling. Same body for known and unknown emails.
    RATE_LIMITED(HttpStatus.TOO_MANY_REQUESTS, "Too many attempts. Try again later."),
    // DELETE /me with a wrong password. Not 401: the session itself is fine.
    PASSWORD_INCORRECT(HttpStatus.FORBIDDEN, "The password is incorrect."),
    // Release (spec 010): the user has not agreed (to the current consent version) that their content goes to the AI
    // provider. No AI call was made; the app shows its consent screen and POSTs /api/v1/me/ai-consent.
    AI_CONSENT_REQUIRED(HttpStatus.FORBIDDEN, "Please review and accept how Voxa uses AI first."),
    // Reports: no such assistant message for this user (unknown, other users' and user messages look the same).
    MESSAGE_NOT_FOUND(HttpStatus.NOT_FOUND, "Message not found.");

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

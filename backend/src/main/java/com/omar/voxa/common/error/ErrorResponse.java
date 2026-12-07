package com.omar.voxa.common.error;

import com.fasterxml.jackson.annotation.JsonInclude;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;

@Schema(description = "Error body returned by every failing /api endpoint")
public record ErrorResponse(
        @Schema(description = "Machine-readable UPPER_SNAKE error code", example = "NOT_FOUND")
        String code,
        @Schema(description = "Human-readable message, safe to show to users", example = "Resource not found.")
        String message,
        @Schema(description = "When the error occurred, ISO-8601 UTC instant", example = "2026-12-05T21:30:00.123Z")
        Instant timestamp,
        @Schema(description = "AI_PROVIDER_BUSY only, best effort: seconds to wait before retrying (1-60). Absent "
                + "when the AI gave no hint", nullable = true, example = "17")
        @JsonInclude(JsonInclude.Include.NON_NULL)
        Long retryAfterSeconds) {

    public ErrorResponse(String code, String message, Instant timestamp) {
        this(code, message, timestamp, null);
    }
}

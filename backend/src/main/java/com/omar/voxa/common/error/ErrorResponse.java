package com.omar.voxa.common.error;

import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;

@Schema(description = "Error body returned by every failing /api endpoint")
public record ErrorResponse(
        @Schema(description = "Machine-readable UPPER_SNAKE error code", example = "NOT_FOUND")
        String code,
        @Schema(description = "Human-readable message, safe to show to users", example = "Resource not found.")
        String message,
        @Schema(description = "When the error occurred, ISO-8601 UTC instant", example = "2026-12-05T21:30:00.123Z")
        Instant timestamp) {
}

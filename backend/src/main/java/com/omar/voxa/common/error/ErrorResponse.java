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
        @Schema(description = "Seconds to wait before retrying, the same as the Retry-After header. Always sent with "
                + "429 codes; AI_PROVIDER_BUSY: best effort (1-60), absent when the AI gave no hint",
                nullable = true, example = "17")
        @JsonInclude(JsonInclude.Include.NON_NULL)
        Long retryAfterSeconds,
        @Schema(description = "DAILY_LIMIT_REACHED only: when the daily counts start again (next 00:00 UTC)",
                nullable = true, example = "2026-12-06T00:00:00Z")
        @JsonInclude(JsonInclude.Include.NON_NULL)
        Instant resetsAt,
        @Schema(description = "DAILY_LIMIT_REACHED only: which limit, CHAT or IMAGE", nullable = true,
                example = "IMAGE")
        @JsonInclude(JsonInclude.Include.NON_NULL)
        String kind) {

    public ErrorResponse(String code, String message, Instant timestamp) {
        this(code, message, timestamp, null, null, null);
    }

    public ErrorResponse(String code, String message, Instant timestamp, Long retryAfterSeconds) {
        this(code, message, timestamp, retryAfterSeconds, null, null);
    }
}

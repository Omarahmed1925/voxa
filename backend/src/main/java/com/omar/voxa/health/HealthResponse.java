package com.omar.voxa.health;

import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;

@Schema(description = "Backend liveness information")
public record HealthResponse(
        @Schema(description = "Always UP when the service answers", example = "UP")
        String status,
        @Schema(description = "Backend application version", example = "0.1.0")
        String version,
        @Schema(description = "Server time as an ISO-8601 UTC instant", example = "2026-12-05T21:30:00.123Z")
        Instant time) {
}

package com.omar.voxa.user;

import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.time.LocalDate;

/**
 * {@code GET /api/v1/me/usage}. Additive only (stage 7 had {@code imageGenerationEnabled}); clients ignore fields
 * they do not know.
 */
@Schema(description = "What the signed-in user can use right now. New fields may be added; ignore unknown ones.")
public record UsageResponse(
        @Schema(description = "Whether the server creates images. When false, hide image actions; existing images "
                + "stay viewable") boolean imageGenerationEnabled,
        @Schema(description = "The UTC day these counts belong to", example = "2026-12-05") LocalDate date,
        @Schema(description = "When the counts start again: the next 00:00 UTC", example = "2026-12-06T00:00:00Z")
        Instant resetsAt,
        @Schema(description = "Text replies today") Count chat,
        @Schema(description = "Images today (the limit is shown even when image generation is off)") Count image) {

    @Schema(description = "Used and allowed today")
    public record Count(@Schema(example = "12") int used, @Schema(example = "30") int limit) {
    }
}

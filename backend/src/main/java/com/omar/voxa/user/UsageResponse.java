package com.omar.voxa.user;

import io.swagger.v3.oas.annotations.media.Schema;

/**
 * {@code GET /api/v1/me/usage}. Stage 8 adds counts and limits as new fields (additive only); clients ignore fields
 * they do not know.
 */
@Schema(description = "What the signed-in user can use right now. New fields may be added; ignore unknown ones.")
public record UsageResponse(
        @Schema(description = "Whether the server creates images. When false, hide image actions; existing images "
                + "stay viewable") boolean imageGenerationEnabled) {
}

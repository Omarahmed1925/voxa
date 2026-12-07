package com.omar.voxa.message.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

@Schema(description = "One page of messages. Pages go from newest to oldest; items within a page are "
        + "chronological (oldest first). To load older messages pass before = the first item's id.")
public record MessagePageResponse(
        List<MessageResponse> items,
        @Schema(description = "Requested page size", example = "30") int size,
        @Schema(description = "Whether older messages exist") boolean hasMore) {
}

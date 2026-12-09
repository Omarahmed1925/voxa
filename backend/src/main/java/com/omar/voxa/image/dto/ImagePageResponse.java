package com.omar.voxa.image.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

@Schema(description = "One page of images, newest first. For older ones pass before = the last item's id.")
public record ImagePageResponse(
        List<ImageItemResponse> items,
        @Schema(description = "Whether older images exist") boolean hasMore) {
}

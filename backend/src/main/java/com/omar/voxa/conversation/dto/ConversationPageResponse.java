package com.omar.voxa.conversation.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import java.util.List;

@Schema(description = "One page of conversations, newest activity first. There is no total count.")
public record ConversationPageResponse(
        List<ConversationResponse> items,
        @Schema(description = "Zero-based page index", example = "0") int page,
        @Schema(description = "Requested page size", example = "20") int size,
        @Schema(description = "Whether a next page exists") boolean hasNext) {
}

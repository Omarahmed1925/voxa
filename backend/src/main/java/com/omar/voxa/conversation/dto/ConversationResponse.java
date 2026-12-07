package com.omar.voxa.conversation.dto;

import com.omar.voxa.conversation.Conversation;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.util.UUID;

@Schema(description = "A conversation of the signed-in user")
public record ConversationResponse(
        @Schema(example = "6a1f0c4e-2b7d-4f3a-9c55-0e8d1b2a3c4d") UUID id,
        @Schema(example = "Trip ideas", maxLength = 100) String title,
        @Schema(example = "2026-12-06T10:00:00Z") Instant createdAt,
        @Schema(description = "Last activity; the list is ordered by it, newest first", example = "2026-12-06T10:05:00Z")
        Instant updatedAt) {

    public static ConversationResponse from(Conversation conversation) {
        return new ConversationResponse(conversation.getId(), conversation.getTitle(), conversation.getCreatedAt(),
                conversation.getUpdatedAt());
    }

    @Override
    public String toString() {
        return "ConversationResponse[id=" + id + "]";
    }
}

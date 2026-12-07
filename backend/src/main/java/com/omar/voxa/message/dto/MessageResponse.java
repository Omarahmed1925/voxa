package com.omar.voxa.message.dto;

import com.omar.voxa.message.Message;
import com.omar.voxa.message.MessageRole;
import com.omar.voxa.message.MessageType;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.util.UUID;

@Schema(description = "A chat message")
public record MessageResponse(
        UUID id,
        MessageRole role,
        MessageType type,
        @Schema(description = "The text", example = "Hello!") String content,
        @Schema(description = "Always null until image messages arrive", nullable = true) String imageUrl,
        Instant createdAt) {

    public static MessageResponse from(Message message) {
        return new MessageResponse(message.getId(), message.getRole(), message.getType(), message.getContent(),
                message.getImageUrl(), message.getCreatedAt());
    }

    @Override
    public String toString() {
        return "MessageResponse[id=" + id + ", role=" + role + "]";
    }
}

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
        @Schema(description = "The text; for an IMAGE message, the prompt it was made from", example = "Hello!")
        String content,
        @Schema(description = "IMAGE messages only: relative path of the image (GET it with the access token); null "
                + "for TEXT", nullable = true, example = "/api/v1/images/3f1c9a52-7d0e-4b6a-9c21-5e8f0a1b2c3d")
        String imageUrl,
        Instant createdAt,
        @Schema(description = "True when the signed-in user reported this assistant message: the app hides it behind "
                + "a notice, and it is left out of the AI's context", example = "false")
        boolean reported) {

    public static MessageResponse from(Message message) {
        return from(message, false);
    }

    public static MessageResponse from(Message message, boolean reported) {
        return new MessageResponse(message.getId(), message.getRole(), message.getType(), message.getContent(),
                message.getImageUrl(), message.getCreatedAt(), reported);
    }

    @Override
    public String toString() {
        return "MessageResponse[id=" + id + ", role=" + role + "]";
    }
}

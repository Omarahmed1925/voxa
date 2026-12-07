package com.omar.voxa.message.dto;

import com.omar.voxa.conversation.dto.ConversationResponse;
import io.swagger.v3.oas.annotations.media.Schema;

@Schema(description = "The stored user message, the assistant's reply and the updated conversation")
public record ChatResponse(MessageResponse userMessage, MessageResponse assistantMessage,
        ConversationResponse conversation) {
}

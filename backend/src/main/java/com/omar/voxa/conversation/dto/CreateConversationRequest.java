package com.omar.voxa.conversation.dto;

import com.omar.voxa.auth.validation.CodePointLength;
import com.omar.voxa.conversation.ConversationRules;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.Pattern;

@Schema(description = "New conversation. A missing or blank title becomes \"New chat\"; otherwise it is trimmed.")
public record CreateConversationRequest(
        @Schema(example = "Trip ideas", maxLength = ConversationRules.TITLE_MAX_CODE_POINTS, nullable = true)
        @CodePointLength(min = 1, max = ConversationRules.TITLE_MAX_CODE_POINTS)
        @Pattern(regexp = ConversationRules.NO_CONTROL_CHARACTERS, message = "must not contain control characters")
        String title) {

    /** Normalizes before validation runs: trimmed, and blank becomes {@code null} (the default title). */
    public CreateConversationRequest {
        title = title == null || title.isBlank() ? null : title.strip();
    }

    @Override
    public String toString() {
        return "CreateConversationRequest[title=****]";
    }
}

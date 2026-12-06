package com.omar.voxa.conversation.dto;

import com.omar.voxa.auth.validation.CodePointLength;
import com.omar.voxa.conversation.ConversationRules;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;

@Schema(description = "New title, trimmed; 1-100 characters (code points), no control characters")
public record RenameConversationRequest(
        @Schema(example = "Trip ideas", minLength = 1, maxLength = ConversationRules.TITLE_MAX_CODE_POINTS)
        @NotNull
        @CodePointLength(min = 1, max = ConversationRules.TITLE_MAX_CODE_POINTS)
        @Pattern(regexp = ConversationRules.NO_CONTROL_CHARACTERS, message = "must not contain control characters")
        String title) {

    public RenameConversationRequest {
        title = title == null ? null : title.strip();
    }

    @Override
    public String toString() {
        return "RenameConversationRequest[title=****]";
    }
}

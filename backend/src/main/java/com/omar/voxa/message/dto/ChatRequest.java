package com.omar.voxa.message.dto;

import com.omar.voxa.auth.validation.CodePointLength;
import com.omar.voxa.message.MessageRules;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;

@Schema(description = "A new user message. Trimmed; 1-4000 characters; no control characters except newline and tab.")
public record ChatRequest(
        @Schema(example = "What should I cook tonight?", maxLength = MessageRules.CONTENT_MAX_CODE_POINTS)
        @NotBlank
        @CodePointLength(min = 1, max = MessageRules.CONTENT_MAX_CODE_POINTS)
        @Pattern(regexp = MessageRules.NO_CONTROL_EXCEPT_NEWLINE_TAB,
                message = "must not contain control characters")
        String content) {

    public ChatRequest {
        content = content == null ? null : content.strip();
    }

    @Override
    public String toString() {
        return "ChatRequest[content=****]";
    }
}

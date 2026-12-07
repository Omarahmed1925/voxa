package com.omar.voxa.message.dto;

import com.omar.voxa.auth.validation.CodePointLength;
import com.omar.voxa.message.MessageRules;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import java.util.UUID;

@Schema(description = "A new user message. Trimmed; 1-4000 characters; no control characters except newline and tab.")
public record ChatRequest(
        @Schema(example = "What should I cook tonight?", maxLength = MessageRules.CONTENT_MAX_CODE_POINTS)
        @NotBlank
        @CodePointLength(min = 1, max = MessageRules.CONTENT_MAX_CODE_POINTS)
        @Pattern(regexp = MessageRules.NO_CONTROL_EXCEPT_NEWLINE_TAB,
                message = "must not contain control characters")
        String content,
        @Schema(description = "Optional. One random UUID per send, reused on Retry. When a send with this id already "
                + "completed in this conversation, the stored exchange is returned and the AI is not called again.",
                nullable = true, example = "3f1c9a52-7d0e-4b6a-9c21-5e8f0a1b2c3d")
        UUID clientMessageId) {

    public ChatRequest {
        content = content == null ? null : content.strip();
    }

    /** Older clients send only the content. */
    public ChatRequest(String content) {
        this(content, null);
    }

    @Override
    public String toString() {
        return "ChatRequest[content=****, clientMessageId=" + clientMessageId + "]";
    }
}

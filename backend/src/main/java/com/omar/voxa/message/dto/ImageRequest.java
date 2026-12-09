package com.omar.voxa.message.dto;

import com.omar.voxa.auth.validation.CodePointLength;
import com.omar.voxa.message.MessageRules;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Pattern;
import java.util.UUID;

@Schema(description = "What to draw. Trimmed; 1-4000 characters; no control characters except newline and tab.")
public record ImageRequest(
        @Schema(example = "A lighthouse at dawn, watercolor", maxLength = MessageRules.CONTENT_MAX_CODE_POINTS)
        @NotBlank
        @CodePointLength(min = 1, max = MessageRules.CONTENT_MAX_CODE_POINTS)
        @Pattern(regexp = MessageRules.NO_CONTROL_EXCEPT_NEWLINE_TAB,
                message = "must not contain control characters")
        String prompt,
        @Schema(description = "Optional, as for /chat: one random UUID per send, reused on Retry.", nullable = true)
        UUID clientMessageId) {

    public ImageRequest {
        prompt = prompt == null ? null : prompt.strip();
    }

    @Override
    public String toString() {
        return "ImageRequest[prompt=****, clientMessageId=" + clientMessageId + "]";
    }
}

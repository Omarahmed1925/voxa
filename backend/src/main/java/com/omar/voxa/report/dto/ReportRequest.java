package com.omar.voxa.report.dto;

import com.omar.voxa.auth.validation.CodePointLength;
import com.omar.voxa.message.MessageRules;
import com.omar.voxa.report.ReportReason;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;

@Schema(description = "A report of an AI reply or image. The note is optional, trimmed, at most 500 characters.")
public record ReportRequest(
        @Schema(example = "OFFENSIVE") @NotNull ReportReason reason,
        @Schema(description = "Optional words for the reviewer", nullable = true, maxLength = 500,
                example = "The reply insults a group of people.")
        @CodePointLength(min = 1, max = 500)
        @Pattern(regexp = MessageRules.NO_CONTROL_EXCEPT_NEWLINE_TAB, message = "must not contain control characters")
        String note) {

    public ReportRequest {
        note = note == null || note.isBlank() ? null : note.strip();
    }

    @Override
    public String toString() {
        // The note is user data: never logged.
        return "ReportRequest[reason=" + reason + ", note=****]";
    }
}

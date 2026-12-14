package com.omar.voxa.report.dto;

import com.omar.voxa.report.ReportKind;
import com.omar.voxa.report.ReportReason;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.util.UUID;

@Schema(description = "A stored report. The reported item is hidden for the user from now on (reported = true in "
        + "the message and gallery lists) and left out of the AI's context.")
public record ReportResponse(
        UUID id,
        ReportKind kind,
        ReportReason reason,
        @Schema(description = "OPEN until the owner reviews it", example = "OPEN") String status,
        Instant createdAt) {
}

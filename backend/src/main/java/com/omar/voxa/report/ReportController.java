package com.omar.voxa.report;

import com.omar.voxa.common.error.ErrorResponse;
import com.omar.voxa.config.OpenApiConfig;
import com.omar.voxa.report.dto.ReportRequest;
import com.omar.voxa.report.dto.ReportResponse;
import com.omar.voxa.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.headers.Header;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RestController;

/** Reporting AI replies and generated images (spec 010 A). Stored for the owner's review; never echoed in logs. */
@RestController
@RequestMapping(path = "/api/v1", produces = MediaType.APPLICATION_JSON_VALUE,
        consumes = MediaType.APPLICATION_JSON_VALUE)
@Tag(name = "Reports", description = "Reporting AI output")
@SecurityRequirement(name = OpenApiConfig.BEARER_AUTH)
@ApiResponse(responseCode = "200", description = "Already reported by this user: the first report (one row)",
        content = @Content(schema = @Schema(implementation = ReportResponse.class)))
@ApiResponse(responseCode = "201", description = "Reported; the item is hidden for the user from now on",
        content = @Content(schema = @Schema(implementation = ReportResponse.class)))
@ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: missing or unknown reason, note over 500 "
        + "characters or with control characters, malformed JSON",
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
@ApiResponse(responseCode = "401", description = "UNAUTHORIZED / TOKEN_EXPIRED / TOKEN_INVALID",
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
@ApiResponse(responseCode = "429", description = "RATE_LIMITED: too many new reports this hour; wait Retry-After "
        + "seconds",
        headers = @Header(name = "Retry-After", description = "Seconds", schema = @Schema(type = "integer")),
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
public class ReportController {

    private final ReportService reportService;

    public ReportController(ReportService reportService) {
        this.reportService = reportService;
    }

    @PostMapping("/messages/{id}/report")
    @Operation(summary = "Report an AI reply", description = "Only the assistant's messages (text or image) in your "
            + "own conversations. An image message is the same report as its image in the gallery.")
    @ApiResponse(responseCode = "404", description = "MESSAGE_NOT_FOUND: unknown id, another user's message, or "
            + "your own (not an assistant) message; malformed ids are 400",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public ResponseEntity<ReportResponse> reportMessage(@AuthenticationPrincipal AuthenticatedUser principal,
            @PathVariable UUID id, @Valid @RequestBody ReportRequest request) {
        return answer(reportService.reportMessage(principal.id(), id, request.reason(), request.note()));
    }

    @PostMapping("/images/{id}/report")
    @Operation(summary = "Report a generated image", description = "Only your own images.")
    @ApiResponse(responseCode = "404", description = "IMAGE_NOT_FOUND: unknown, malformed or another user's id",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public ResponseEntity<ReportResponse> reportImage(@AuthenticationPrincipal AuthenticatedUser principal,
            @PathVariable("id") String id, @Valid @RequestBody ReportRequest request) {
        return answer(reportService.reportImage(principal.id(), id, request.reason(), request.note()));
    }

    private static ResponseEntity<ReportResponse> answer(ReportService.Result result) {
        return ResponseEntity.status(result.created() ? HttpStatus.CREATED : HttpStatus.OK).body(result.report());
    }
}

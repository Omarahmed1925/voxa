package com.omar.voxa.message;

import com.omar.voxa.common.error.ErrorResponse;
import com.omar.voxa.config.OpenApiConfig;
import com.omar.voxa.consent.RequiresAiConsent;
import com.omar.voxa.message.dto.ChatRequest;
import com.omar.voxa.message.dto.ChatResponse;
import com.omar.voxa.message.dto.ImageRequest;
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
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

/** Stage 7: image turns and {@code /assist} routing. Foreign and unknown conversation ids answer the same 404. */
@RestController
@RequestMapping(path = "/api/v1/conversations/{id}")
@Tag(name = "Conversations", description = "The signed-in user's conversations")
@SecurityRequirement(name = OpenApiConfig.BEARER_AUTH)
@ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: blank, over 4000 characters, control characters "
        + "other than newline and tab, malformed JSON, or malformed id",
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
@ApiResponse(responseCode = "401", description = "UNAUTHORIZED / TOKEN_EXPIRED / TOKEN_INVALID",
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
@ApiResponse(responseCode = "403", description = RequiresAiConsent.DOC_403,
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
@ApiResponse(responseCode = "404", description = "CONVERSATION_NOT_FOUND (checked before anything else but consent)",
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
@ApiResponse(responseCode = "429", description = "Stage 8, with Retry-After: DAILY_LIMIT_REACHED (kind CHAT or IMAGE "
        + "by the answer's kind; the classification is free; resetsAt = next 00:00 UTC), IMAGE_IN_PROGRESS (another "
        + "image of this user is still being created), TOO_MANY_STREAMS (streams). The streamed /assist decides after "
        + "the stream started: these then arrive as its `error` event; it answers JSON 429 before streaming only when "
        + "both daily limits are used up",
        headers = @Header(name = "Retry-After", description = "Seconds", schema = @Schema(type = "integer")),
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
public class AssistController {

    private final ImageTurnService imageTurnService;
    private final AssistService assistService;

    public AssistController(ImageTurnService imageTurnService, AssistService assistService) {
        this.imageTurnService = imageTurnService;
        this.assistService = assistService;
    }

    @PostMapping(path = "/image", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    @Operation(summary = "Create an image", description = "Stores the user message and an assistant IMAGE message "
            + "(content = the prompt, imageUrl = GET it with the access token). On any AI failure nothing is stored. "
            + "Can take up to about two minutes.")
    @ApiResponse(responseCode = "201", description = "Both messages stored",
            content = @Content(schema = @Schema(implementation = ChatResponse.class)))
    @ApiResponse(responseCode = "502", description = "AI_PROVIDER_ERROR: no image (blocked, empty, invalid, timeout)",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "503", description = "IMAGE_GENERATION_DISABLED (no Retry-After), or "
            + "AI_PROVIDER_BUSY: try again after Retry-After seconds",
            headers = @Header(name = "Retry-After", description = "Seconds (busy only)",
                    schema = @Schema(type = "integer")),
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @RequiresAiConsent
    public ChatResponse image(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @PathVariable UUID id,
            @Valid @RequestBody ImageRequest request) {
        return imageTurnService.create(principal.id(), id, request.prompt(), request.clientMessageId());
    }

    @PostMapping(path = "/assist", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.APPLICATION_JSON_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    @Operation(summary = "Send a message; the assistant answers with text or an image", description = "With image "
            + "generation off this is /chat. With it on, one short classification decides; anything unclear is "
            + "text. An image failure is answered like /image (502/503), never as text.")
    @ApiResponse(responseCode = "201", description = "Both messages stored; assistantMessage.type is TEXT or IMAGE",
            content = @Content(schema = @Schema(implementation = ChatResponse.class)))
    @ApiResponse(responseCode = "502", description = "AI_PROVIDER_ERROR",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "503", description = "AI_PROVIDER_BUSY, with Retry-After",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @RequiresAiConsent
    public ChatResponse assist(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @PathVariable UUID id,
            @Valid @RequestBody ChatRequest request) {
        return assistService.assist(principal.id(), id, request.content(), request.clientMessageId());
    }

    @PostMapping(path = "/assist/stream", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.TEXT_EVENT_STREAM_VALUE)
    @Operation(summary = "/assist, streamed (Server-Sent Events)", description = """
            The events of /chat/stream (delta, done, error, keepalive comments). With image generation on, an image \
            answer sends one `pending` {"type":"IMAGE"} event first, no deltas, then `done` whose assistantMessage \
            is the IMAGE message, or `error`.""")
    @ApiResponse(responseCode = "200", description = "The event stream",
            content = @Content(mediaType = MediaType.TEXT_EVENT_STREAM_VALUE))
    @ApiResponse(responseCode = "503", description = "AI_PROVIDER_BUSY: too many streams right now",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE,
                    schema = @Schema(implementation = ErrorResponse.class)))
    @RequiresAiConsent
    public ResponseEntity<SseEmitter> assistStream(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @PathVariable UUID id,
            @Valid @RequestBody ChatRequest request) {
        SseEmitter emitter = assistService.assistStream(principal.id(), id, request.content(),
                request.clientMessageId());
        return ResponseEntity.ok()
                .header(HttpHeaders.CACHE_CONTROL, "no-store")
                .header("X-Accel-Buffering", "no")
                .body(emitter);
    }
}

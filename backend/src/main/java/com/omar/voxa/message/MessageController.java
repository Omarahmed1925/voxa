package com.omar.voxa.message;

import com.omar.voxa.common.error.ErrorResponse;
import com.omar.voxa.config.OpenApiConfig;
import com.omar.voxa.consent.RequiresAiConsent;
import com.omar.voxa.message.dto.ChatRequest;
import com.omar.voxa.message.dto.ChatResponse;
import com.omar.voxa.message.dto.MessagePageResponse;
import com.omar.voxa.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.headers.Header;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import java.util.UUID;
import org.springframework.http.HttpHeaders;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.servlet.mvc.method.annotation.SseEmitter;

/** Messages of the signed-in user's conversations. Foreign and unknown conversation ids answer the same 404. */
@RestController
@Validated
@RequestMapping(path = "/api/v1/conversations/{id}", produces = MediaType.APPLICATION_JSON_VALUE)
@Tag(name = "Conversations", description = "The signed-in user's conversations")
@SecurityRequirement(name = OpenApiConfig.BEARER_AUTH)
@ApiResponse(responseCode = "401", description = "UNAUTHORIZED: no access token. TOKEN_EXPIRED: refresh and retry. "
        + "TOKEN_INVALID: log in again",
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
@ApiResponse(responseCode = "404", description = "CONVERSATION_NOT_FOUND: no such conversation for this user "
        + "(unknown and other users' ids look the same)",
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
public class MessageController {

    /** Stage 8 limits of /chat and /chat/stream (checked after 404 and the replay, before any AI call or write). */
    private static final String LIMITS_429 = "DAILY_LIMIT_REACHED (kind CHAT, resetsAt = next 00:00 UTC) or, "
            + "streams only, TOO_MANY_STREAMS (2 per user): wait Retry-After seconds. A replay is never limited";

    private final ChatService chatService;
    private final ChatStreamService chatStreamService;

    public MessageController(ChatService chatService, ChatStreamService chatStreamService) {
        this.chatService = chatService;
        this.chatStreamService = chatStreamService;
    }

    @GetMapping("/messages")
    @Operation(summary = "List messages", description = "Keyset paged, newest page first; items are chronological "
            + "within a page. For older messages pass before = the first item's id of the page you hold.")
    @ApiResponse(responseCode = "200", description = "One page",
            content = @Content(schema = @Schema(implementation = MessagePageResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: size outside 1-50, before is not a message "
            + "of this conversation, or malformed id",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public MessagePageResponse messages(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @PathVariable UUID id,
            @RequestParam(required = false) UUID before,
            @RequestParam(defaultValue = "" + MessageRules.DEFAULT_PAGE_SIZE)
            @Min(1) @Max(MessageRules.MAX_PAGE_SIZE) int size) {
        return chatService.messages(principal.id(), id, before, size);
    }

    @PostMapping(path = "/chat", consumes = MediaType.APPLICATION_JSON_VALUE)
    @ResponseStatus(HttpStatus.CREATED)
    @Operation(summary = "Send a message and get the assistant's reply", description = "Not streamed (the app uses "
            + "/chat/stream; this stays as the fallback). On any AI failure nothing is stored: retry with the same "
            + "text and clientMessageId. A clientMessageId that already completed returns the stored exchange. The "
            + "first message of a \"New chat\" sets the title. Can take up to about 61 seconds.")
    @ApiResponse(responseCode = "201", description = "Both messages stored",
            content = @Content(schema = @Schema(implementation = ChatResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: blank, over 4000 characters, control "
            + "characters other than newline and tab, malformed JSON, or malformed id",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = LIMITS_429,
            headers = @Header(name = "Retry-After", description = "Seconds", schema = @Schema(type = "integer")),
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "502", description = "AI_PROVIDER_ERROR: the assistant could not answer",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "503", description = "AI_PROVIDER_BUSY: try again after Retry-After seconds",
            headers = @Header(name = "Retry-After", description = "Seconds", schema = @Schema(type = "integer")),
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "403", description = RequiresAiConsent.DOC_403,
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @RequiresAiConsent
    public ChatResponse chat(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @PathVariable UUID id,
            @Valid @RequestBody ChatRequest request) {
        return chatService.chat(principal.id(), id, request.content(), request.clientMessageId());
    }

    @PostMapping(path = "/chat/stream", consumes = MediaType.APPLICATION_JSON_VALUE,
            produces = MediaType.TEXT_EVENT_STREAM_VALUE)
    @Operation(summary = "Send a message and stream the assistant's reply (Server-Sent Events)", description = """
            Validation, ownership (404) and a full server (503) are answered before streaming, as JSON errors.             Then text/event-stream with these events, each with JSON data:             `delta` {"text"} once per chunk (never empty);             `done` {"userMessage","assistantMessage","conversation"} (the /chat body) once both messages are             stored, the last event;             `error` {"code":"AI_PROVIDER_BUSY"|"AI_PROVIDER_ERROR","message","retryAfterSeconds"?} the last event,             nothing stored. Comment lines (`:keepalive`) arrive about every 15 s. Only a complete reply is stored:             on error, a disconnect or the 120 s deadline nothing is, so a retry (same text and clientMessageId)             starts a fresh turn. A clientMessageId that already completed answers with `done` only. Sends             Cache-Control: no-store and X-Accel-Buffering: no; proxies must not buffer or compress it.""")
    @ApiResponse(responseCode = "200", description = "The event stream",
            content = @Content(mediaType = MediaType.TEXT_EVENT_STREAM_VALUE))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: as /chat",
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE,
                    schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = LIMITS_429,
            headers = @Header(name = "Retry-After", description = "Seconds", schema = @Schema(type = "integer")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE,
                    schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "503", description = "AI_PROVIDER_BUSY: too many streams right now; try again after "
            + "Retry-After seconds",
            headers = @Header(name = "Retry-After", description = "Seconds", schema = @Schema(type = "integer")),
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE,
                    schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "403", description = RequiresAiConsent.DOC_403,
            content = @Content(mediaType = MediaType.APPLICATION_JSON_VALUE,
                    schema = @Schema(implementation = ErrorResponse.class)))
    @RequiresAiConsent
    public ResponseEntity<SseEmitter> stream(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @PathVariable UUID id,
            @Valid @RequestBody ChatRequest request) {
        SseEmitter emitter = chatStreamService.stream(principal.id(), id, request.content(),
                request.clientMessageId());
        return ResponseEntity.ok()
                // Never cached or stored by an intermediary; nginx must not buffer (research 006 section 4).
                .header(HttpHeaders.CACHE_CONTROL, "no-store")
                .header("X-Accel-Buffering", "no")
                .body(emitter);
    }
}

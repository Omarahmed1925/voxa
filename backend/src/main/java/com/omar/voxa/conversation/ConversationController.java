package com.omar.voxa.conversation;

import com.omar.voxa.common.error.ErrorResponse;
import com.omar.voxa.config.OpenApiConfig;
import com.omar.voxa.conversation.dto.ConversationPageResponse;
import com.omar.voxa.conversation.dto.ConversationResponse;
import com.omar.voxa.conversation.dto.CreateConversationRequest;
import com.omar.voxa.conversation.dto.RenameConversationRequest;
import com.omar.voxa.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.validation.Valid;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import java.net.URI;
import java.util.UUID;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.http.ResponseEntity;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.validation.annotation.Validated;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PatchMapping;
import org.springframework.web.bind.annotation.PathVariable;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.RequestParam;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;
import org.springframework.web.servlet.support.ServletUriComponentsBuilder;

/**
 * The signed-in user's conversations. The owner is always the token's user; ids of other users' conversations
 * answer exactly like unknown ids (404 CONVERSATION_NOT_FOUND).
 */
@RestController
@Validated
@RequestMapping(path = "/api/v1/conversations", produces = MediaType.APPLICATION_JSON_VALUE)
@Tag(name = "Conversations", description = "The signed-in user's conversations")
@SecurityRequirement(name = OpenApiConfig.BEARER_AUTH)
@ApiResponse(responseCode = "401", description = "UNAUTHORIZED: no access token. TOKEN_EXPIRED: refresh and retry. "
        + "TOKEN_INVALID: log in again",
        content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
public class ConversationController {

    private static final String NOT_FOUND = "CONVERSATION_NOT_FOUND: no such conversation for this user "
            + "(unknown and other users' ids look the same)";

    private final ConversationService conversationService;

    public ConversationController(ConversationService conversationService) {
        this.conversationService = conversationService;
    }

    @GetMapping
    @Operation(summary = "List conversations", description = "Newest activity first (updated_at, then id). "
            + "Paged without a total count: use hasNext.")
    @ApiResponse(responseCode = "200", description = "One page",
            content = @Content(schema = @Schema(implementation = ConversationPageResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: page < 0, or size outside 1-50",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public ConversationPageResponse list(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @RequestParam(defaultValue = "0") @Min(0) int page,
            @RequestParam(defaultValue = "" + ConversationRules.DEFAULT_PAGE_SIZE)
            @Min(1) @Max(ConversationRules.MAX_PAGE_SIZE) int size) {
        return conversationService.list(principal.id(), page, size);
    }

    @PostMapping
    @Operation(summary = "Create a conversation", description = "The body is optional. A missing or blank title "
            + "becomes \"New chat\".")
    @ApiResponse(responseCode = "201", description = "Created; Location points at the new conversation",
            content = @Content(schema = @Schema(implementation = ConversationResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: title over 100 characters, control "
            + "characters, or malformed JSON",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public ResponseEntity<ConversationResponse> create(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @Valid @RequestBody(required = false) CreateConversationRequest request) {
        String title = request == null ? null : request.title();
        ConversationResponse created = conversationService.create(principal.id(), title);
        URI location = ServletUriComponentsBuilder.fromCurrentRequest().path("/{id}")
                .buildAndExpand(created.id()).toUri();
        return ResponseEntity.created(location).body(created);
    }

    @PatchMapping(path = "/{id}", consumes = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Rename a conversation", description = "Trims the title and moves the conversation to the "
            + "top of the list (updatedAt changes).")
    @ApiResponse(responseCode = "200", description = "Renamed",
            content = @Content(schema = @Schema(implementation = ConversationResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: blank or missing title, over 100 "
            + "characters, control characters, malformed JSON, or malformed id",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = NOT_FOUND,
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public ConversationResponse rename(
            @AuthenticationPrincipal AuthenticatedUser principal,
            @PathVariable UUID id,
            @Valid @RequestBody RenameConversationRequest request) {
        return conversationService.rename(principal.id(), id, request.title());
    }

    @DeleteMapping("/{id}")
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Operation(summary = "Delete a conversation", description = "Permanent; stage 4 messages are deleted with it.")
    @ApiResponse(responseCode = "204", description = "Deleted")
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: malformed id",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "404", description = NOT_FOUND,
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public void delete(@AuthenticationPrincipal AuthenticatedUser principal, @PathVariable UUID id) {
        conversationService.delete(principal.id(), id);
    }
}

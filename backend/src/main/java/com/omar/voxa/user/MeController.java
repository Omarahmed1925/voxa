package com.omar.voxa.user;

import com.omar.voxa.auth.ClientIpResolver;
import com.omar.voxa.common.error.ErrorResponse;
import com.omar.voxa.config.OpenApiConfig;
import com.omar.voxa.security.AuthenticatedUser;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import jakarta.servlet.http.HttpServletRequest;
import jakarta.validation.Valid;
import org.springframework.http.HttpStatus;
import org.springframework.http.MediaType;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.DeleteMapping;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.PostMapping;
import org.springframework.web.bind.annotation.RequestBody;
import org.springframework.web.bind.annotation.RequestMapping;
import org.springframework.web.bind.annotation.ResponseStatus;
import org.springframework.web.bind.annotation.RestController;

/** The signed-in user's own resources: read, and delete the account (stage 8). */
@RestController
@RequestMapping(path = "/api/v1/me", produces = MediaType.APPLICATION_JSON_VALUE)
@Tag(name = "Me", description = "The signed-in user")
@SecurityRequirement(name = OpenApiConfig.BEARER_AUTH)
public class MeController {

    private final UserService userService;
    private final AccountDeletionService accountDeletionService;
    private final ClientIpResolver clientIpResolver;
    private final AiConsentService aiConsentService;

    public MeController(UserService userService, AccountDeletionService accountDeletionService,
            ClientIpResolver clientIpResolver, AiConsentService aiConsentService) {
        this.userService = userService;
        this.accountDeletionService = accountDeletionService;
        this.clientIpResolver = clientIpResolver;
        this.aiConsentService = aiConsentService;
    }

    @PostMapping(path = "/ai-consent", consumes = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Agree to the AI consent", description = "Records that the user agreed that their typed or "
            + "transcribed messages, the conversation context and image prompts are sent to Google Gemini to answer. "
            + "Idempotent: agreeing again keeps the first time. Until then the chat, assist and image endpoints "
            + "answer 403 AI_CONSENT_REQUIRED.")
    @ApiResponse(responseCode = "200", description = "The user, with aiConsent true",
            content = @Content(schema = @Schema(implementation = UserResponse.class)))
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: missing version, or not the current consent "
            + "version (update the app), malformed JSON",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED / TOKEN_EXPIRED / TOKEN_INVALID",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public UserResponse agreeToAi(@AuthenticationPrincipal AuthenticatedUser principal,
            @Valid @RequestBody AiConsentRequest request) {
        return aiConsentService.agree(principal.id(), request.version());
    }

    @GetMapping
    @Operation(summary = "Current user", description = "Used by the app on start to check the stored session.")
    @ApiResponse(responseCode = "200", description = "The signed-in user",
            content = @Content(schema = @Schema(implementation = UserResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED: no access token. TOKEN_EXPIRED: refresh and "
            + "retry. TOKEN_INVALID: log in again",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public UserResponse me(@AuthenticationPrincipal AuthenticatedUser principal) {
        return userService.getCurrentUser(principal.id());
    }

    @DeleteMapping(consumes = MediaType.APPLICATION_JSON_VALUE)
    @ResponseStatus(HttpStatus.NO_CONTENT)
    @Operation(summary = "Delete the account", description = "Permanently deletes the user and all their data "
            + "(conversations, messages, images and their files, usage counts, sessions) in one step. Needs the "
            + "current password. Afterwards every token of the user is refused (401 TOKEN_INVALID).")
    @ApiResponse(responseCode = "204", description = "Deleted")
    @ApiResponse(responseCode = "400", description = "VALIDATION_ERROR: missing or blank password, malformed JSON",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED / TOKEN_EXPIRED / TOKEN_INVALID (also when the "
            + "account is already deleted)",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "403", description = "PASSWORD_INCORRECT: nothing was deleted",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    @ApiResponse(responseCode = "429", description = "RATE_LIMITED: too many wrong passwords (shared with login); "
            + "wait Retry-After seconds",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public void delete(@AuthenticationPrincipal AuthenticatedUser principal,
            @Valid @RequestBody DeleteAccountRequest request, HttpServletRequest http) {
        accountDeletionService.delete(principal.id(), request.password(), clientIpResolver.resolve(http));
    }
}

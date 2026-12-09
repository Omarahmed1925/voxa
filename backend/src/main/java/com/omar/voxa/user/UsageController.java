package com.omar.voxa.user;

import com.omar.voxa.common.error.ErrorResponse;
import com.omar.voxa.config.FeatureFlags;
import com.omar.voxa.config.OpenApiConfig;
import com.omar.voxa.security.AuthenticatedUser;
import com.omar.voxa.usage.UsageService;
import io.swagger.v3.oas.annotations.Operation;
import io.swagger.v3.oas.annotations.media.Content;
import io.swagger.v3.oas.annotations.media.Schema;
import io.swagger.v3.oas.annotations.responses.ApiResponse;
import io.swagger.v3.oas.annotations.security.SecurityRequirement;
import io.swagger.v3.oas.annotations.tags.Tag;
import org.springframework.http.MediaType;
import org.springframework.security.core.annotation.AuthenticationPrincipal;
import org.springframework.web.bind.annotation.GetMapping;
import org.springframework.web.bind.annotation.RestController;

/** {@code /api/v1/me/usage}: the image flag (stage 7) and today's counts and limits (stage 8). */
@RestController
@Tag(name = "Me", description = "The signed-in user")
@SecurityRequirement(name = OpenApiConfig.BEARER_AUTH)
public class UsageController {

    private final FeatureFlags featureFlags;
    private final UsageService usageService;

    public UsageController(FeatureFlags featureFlags, UsageService usageService) {
        this.featureFlags = featureFlags;
        this.usageService = usageService;
    }

    @GetMapping(path = "/api/v1/me/usage", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Usage and feature flags", description = "Today's counts (UTC day) and limits, and the "
            + "image flag. Read after login, on Profile and after each counted action. Read-only.")
    @ApiResponse(responseCode = "200", description = "Counts, limits and flags",
            content = @Content(schema = @Schema(implementation = UsageResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED / TOKEN_EXPIRED / TOKEN_INVALID",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public UsageResponse usage(@AuthenticationPrincipal AuthenticatedUser principal) {
        UsageService.Today today = usageService.today(principal.id());
        return new UsageResponse(featureFlags.imageGenerationEnabled(), today.date(), today.resetsAt(),
                new UsageResponse.Count(today.chatUsed(), today.chatLimit()),
                new UsageResponse.Count(today.imageUsed(), today.imageLimit()));
    }
}

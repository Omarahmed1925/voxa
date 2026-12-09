package com.omar.voxa.user;

import com.omar.voxa.common.error.ErrorResponse;
import com.omar.voxa.config.FeatureFlags;
import com.omar.voxa.config.OpenApiConfig;
import com.omar.voxa.security.AuthenticatedUser;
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

/** {@code /api/v1/me/usage}: introduced in stage 7 with the image flag; stage 8 adds counts and limits here. */
@RestController
@Tag(name = "Me", description = "The signed-in user")
@SecurityRequirement(name = OpenApiConfig.BEARER_AUTH)
public class UsageController {

    private final FeatureFlags featureFlags;

    public UsageController(FeatureFlags featureFlags) {
        this.featureFlags = featureFlags;
    }

    @GetMapping(path = "/api/v1/me/usage", produces = MediaType.APPLICATION_JSON_VALUE)
    @Operation(summary = "Usage and feature flags", description = "Read after login. A flag change on the server "
            + "needs no app update.")
    @ApiResponse(responseCode = "200", description = "The current flags",
            content = @Content(schema = @Schema(implementation = UsageResponse.class)))
    @ApiResponse(responseCode = "401", description = "UNAUTHORIZED / TOKEN_EXPIRED / TOKEN_INVALID",
            content = @Content(schema = @Schema(implementation = ErrorResponse.class)))
    public UsageResponse usage(@AuthenticationPrincipal AuthenticatedUser principal) {
        return new UsageResponse(featureFlags.imageGenerationEnabled());
    }
}

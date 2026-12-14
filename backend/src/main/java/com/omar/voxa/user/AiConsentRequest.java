package com.omar.voxa.user;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.Max;
import jakarta.validation.constraints.Min;
import jakarta.validation.constraints.NotNull;

@Schema(description = "Agreement to the AI consent text the app showed")
public record AiConsentRequest(
        @Schema(description = "The version of the consent text shown; must be the server's current version",
                example = "1")
        @NotNull @Min(AiConsentService.CURRENT_VERSION) @Max(AiConsentService.CURRENT_VERSION) Integer version) {
}

package com.omar.voxa.user;

import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.util.UUID;

@Schema(description = "The signed-in user")
public record UserResponse(
        @Schema(example = "0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11") UUID id,
        @Schema(example = "omar@example.com") String email,
        @Schema(example = "Omar") String displayName,
        @Schema(example = "2026-12-06T10:00:00Z") Instant createdAt,
        @Schema(description = "True once the user agreed (to the current consent version) that their messages and "
                + "image prompts are sent to Google Gemini. While false, the AI endpoints answer 403 "
                + "AI_CONSENT_REQUIRED; agree with POST /api/v1/me/ai-consent", example = "true")
        boolean aiConsent) {

    public static UserResponse from(User user) {
        return new UserResponse(user.getId(), user.getEmail(), user.getDisplayName(), user.getCreatedAt(),
                AiConsentService.isCurrent(user.getAiConsentVersion()));
    }

    @Override
    public String toString() {
        return "UserResponse[id=" + id + "]";
    }
}

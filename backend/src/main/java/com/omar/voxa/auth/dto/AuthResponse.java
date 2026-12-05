package com.omar.voxa.auth.dto;

import com.omar.voxa.user.UserResponse;
import io.swagger.v3.oas.annotations.media.Schema;

@Schema(description = "A new token pair and the signed-in user")
public record AuthResponse(
        @Schema(description = "JWT for the Authorization: Bearer header; valid for 15 minutes by default")
        String accessToken,
        @Schema(description = "Opaque single-use token for POST /api/v1/auth/refresh; valid for 30 days by default")
        String refreshToken,
        UserResponse user) {

    @Override
    public String toString() {
        // Tokens and the user's email never end up in logs through toString.
        return "AuthResponse[accessToken=****, refreshToken=****, user=****]";
    }
}

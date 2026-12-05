package com.omar.voxa.auth.dto;

import com.omar.voxa.auth.validation.AuthRules;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

@Schema(description = "The refresh token from the last AuthResponse. It is single-use: a successful refresh revokes it.")
public record RefreshRequest(
        @Schema(example = "9fQ1m2...") @NotBlank @Size(max = AuthRules.REFRESH_TOKEN_MAX_LENGTH) String refreshToken) {

    @Override
    public String toString() {
        return "RefreshRequest[refreshToken=****]";
    }
}

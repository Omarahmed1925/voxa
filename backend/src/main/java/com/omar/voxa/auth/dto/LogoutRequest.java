package com.omar.voxa.auth.dto;

import com.omar.voxa.auth.validation.AuthRules;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

@Schema(description = "The refresh token of the session to end. Only this token is revoked.")
public record LogoutRequest(
        @Schema(example = "9fQ1m2...") @NotBlank @Size(max = AuthRules.REFRESH_TOKEN_MAX_LENGTH) String refreshToken) {

    @Override
    public String toString() {
        return "LogoutRequest[refreshToken=****]";
    }
}

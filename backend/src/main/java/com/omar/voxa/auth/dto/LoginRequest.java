package com.omar.voxa.auth.dto;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import java.util.Locale;

@Schema(description = "Credentials. Email is trimmed and lower-cased; the password is used exactly as sent.")
public record LoginRequest(
        @Schema(example = "omar@example.com") @NotBlank String email,
        @Schema(example = "s3cretpass", format = "password") @NotBlank String password) {

    public LoginRequest {
        email = email == null ? null : email.strip().toLowerCase(Locale.ROOT);
    }

    @Override
    public String toString() {
        return "LoginRequest[password=****]";
    }
}

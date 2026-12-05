package com.omar.voxa.auth.dto;

import com.omar.voxa.auth.validation.AuthRules;
import com.omar.voxa.auth.validation.CodePointLength;
import com.omar.voxa.auth.validation.ValidPassword;
import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import jakarta.validation.constraints.Pattern;
import jakarta.validation.constraints.Size;
import java.util.Locale;

@Schema(description = "New account. Email is trimmed and lower-cased; the display name is trimmed.")
public record RegisterRequest(
        @Schema(example = "omar@example.com", maxLength = AuthRules.EMAIL_MAX_LENGTH)
        @NotBlank
        @Size(max = AuthRules.EMAIL_MAX_LENGTH)
        @Pattern(regexp = AuthRules.EMAIL_PATTERN, message = "must be a valid email address")
        String email,

        @Schema(example = "s3cretpass", format = "password",
                description = "8+ characters, at most 72 UTF-8 bytes, at least one letter and one digit")
        @NotBlank
        @ValidPassword
        String password,

        @Schema(example = "Omar", minLength = AuthRules.DISPLAY_NAME_MIN_CODE_POINTS,
                maxLength = AuthRules.DISPLAY_NAME_MAX_CODE_POINTS)
        @NotNull
        @CodePointLength(min = AuthRules.DISPLAY_NAME_MIN_CODE_POINTS, max = AuthRules.DISPLAY_NAME_MAX_CODE_POINTS)
        String displayName) {

    /** Normalizes before validation runs. The password is never trimmed or changed. */
    public RegisterRequest {
        email = email == null ? null : email.strip().toLowerCase(Locale.ROOT);
        displayName = displayName == null ? null : displayName.strip();
    }

    @Override
    public String toString() {
        return "RegisterRequest[password=****]";
    }
}

package com.omar.voxa.user;

import io.swagger.v3.oas.annotations.media.Schema;
import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.Size;

@Schema(description = "Confirms account deletion with the current password")
public record DeleteAccountRequest(
        @Schema(example = "s3cretpass", format = "password") @NotBlank @Size(max = 1000) String password) {

    @Override
    public String toString() {
        return "DeleteAccountRequest[password=****]";
    }
}

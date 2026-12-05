package com.omar.voxa.security;

import jakarta.validation.constraints.NotBlank;
import jakarta.validation.constraints.NotNull;
import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * JWT settings, validated at startup in every profile (see {@link ValidJwtProperties}).
 *
 * <p>The checks on the secret's content are class-level on purpose: Spring Boot's startup failure report
 * prints the rejected value of a failed field constraint, and the secret must never be printed.
 */
@Validated
@ValidJwtProperties
@ConfigurationProperties("voxa.jwt")
public record JwtProperties(
        @NotBlank(message = "JWT_SECRET is not set (voxa.jwt.secret). Generate one with: openssl rand -base64 48")
        String secret,
        @NotNull Duration accessTokenTtl,
        @NotNull Duration refreshTokenTtl) {

    /** HS256 needs a key of at least 256 bits. */
    public static final int MIN_SECRET_BYTES = 32;

    @Override
    public String toString() {
        return "JwtProperties[secret=****, accessTokenTtl=" + accessTokenTtl + ", refreshTokenTtl=" + refreshTokenTtl
                + "]";
    }
}

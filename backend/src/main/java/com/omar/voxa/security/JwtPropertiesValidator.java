package com.omar.voxa.security;

import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;
import java.nio.charset.StandardCharsets;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;

public class JwtPropertiesValidator implements ConstraintValidator<ValidJwtProperties, JwtProperties> {

    private static final String GENERATE_HINT = "Generate one with: openssl rand -base64 48";
    static final String UNRESOLVED_MESSAGE =
            "JWT_SECRET is not set (voxa.jwt.secret still holds an unresolved placeholder). " + GENERATE_HINT;
    static final String TOO_SHORT_MESSAGE = "JWT_SECRET (voxa.jwt.secret) must be at least "
            + JwtProperties.MIN_SECRET_BYTES + " bytes (256 bits) for HS256. " + GENERATE_HINT;
    static final String ACCESS_TTL_MESSAGE =
            "JWT_ACCESS_TOKEN_TTL (voxa.jwt.access-token-ttl) must be a positive duration, for example PT15M";
    static final String REFRESH_TTL_MESSAGE =
            "JWT_REFRESH_TOKEN_TTL (voxa.jwt.refresh-token-ttl) must be a positive duration, for example P30D";

    @Override
    public boolean isValid(JwtProperties properties, ConstraintValidatorContext context) {
        if (properties == null) {
            return true;
        }
        List<String> problems = new ArrayList<>();
        String secret = properties.secret();
        // Blank is reported by @NotBlank on the field.
        if (secret != null && !secret.isBlank()) {
            // Spring's lenient placeholder binding can bind the literal "${JWT_SECRET}" when the variable is unset.
            if (secret.contains("${")) {
                problems.add(UNRESOLVED_MESSAGE);
            } else if (secret.getBytes(StandardCharsets.UTF_8).length < JwtProperties.MIN_SECRET_BYTES) {
                problems.add(TOO_SHORT_MESSAGE);
            }
        }
        if (!isPositive(properties.accessTokenTtl())) {
            problems.add(ACCESS_TTL_MESSAGE);
        }
        if (!isPositive(properties.refreshTokenTtl())) {
            problems.add(REFRESH_TTL_MESSAGE);
        }
        if (problems.isEmpty()) {
            return true;
        }
        context.disableDefaultConstraintViolation();
        // Class-level violations: Boot's failure report shows the reason but no rejected value.
        problems.forEach(problem -> context.buildConstraintViolationWithTemplate(problem).addConstraintViolation());
        return false;
    }

    private static boolean isPositive(Duration duration) {
        // null is reported by @NotNull on the field.
        return duration == null || (!duration.isNegative() && !duration.isZero());
    }
}

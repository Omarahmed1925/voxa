package com.omar.voxa.security;

import jakarta.validation.Constraint;
import jakarta.validation.Payload;
import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * Class-level checks for {@link JwtProperties}: the secret is resolved (no leftover placeholder) and at least
 * 32 UTF-8 bytes, and both TTLs are positive. Messages name the env var and never contain the secret or its length.
 */
@Documented
@Constraint(validatedBy = JwtPropertiesValidator.class)
@Target(ElementType.TYPE)
@Retention(RetentionPolicy.RUNTIME)
public @interface ValidJwtProperties {

    String message() default "Invalid JWT settings";

    Class<?>[] groups() default {};

    Class<? extends Payload>[] payload() default {};
}

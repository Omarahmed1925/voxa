package com.omar.voxa.auth.validation;

import jakarta.validation.Constraint;
import jakarta.validation.Payload;
import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/**
 * New-password rule (registration): at least {@link AuthRules#PASSWORD_MIN_CODE_POINTS} code points, at most
 * {@link AuthRules#PASSWORD_MAX_UTF8_BYTES} UTF-8 bytes, at least one letter and one ASCII digit.
 * {@code null} is valid here; pair with {@code @NotBlank}.
 */
@Documented
@Constraint(validatedBy = ValidPasswordValidator.class)
@Target({ElementType.FIELD, ElementType.PARAMETER, ElementType.RECORD_COMPONENT})
@Retention(RetentionPolicy.RUNTIME)
public @interface ValidPassword {

    String message() default "must be a valid password";

    Class<?>[] groups() default {};

    Class<? extends Payload>[] payload() default {};
}

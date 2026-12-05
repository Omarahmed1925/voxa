package com.omar.voxa.config;

import jakarta.validation.Constraint;
import jakarta.validation.Payload;
import java.lang.annotation.Documented;
import java.lang.annotation.ElementType;
import java.lang.annotation.Retention;
import java.lang.annotation.RetentionPolicy;
import java.lang.annotation.Target;

/** url, username and password are set and contain no unresolved placeholder. */
@Documented
@Constraint(validatedBy = DatabasePropertiesValidator.class)
@Target(ElementType.TYPE)
@Retention(RetentionPolicy.RUNTIME)
public @interface ValidDatabaseProperties {

    String message() default "Invalid datasource settings";

    Class<?>[] groups() default {};

    Class<? extends Payload>[] payload() default {};
}

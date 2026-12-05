package com.omar.voxa.config;

import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.validation.annotation.Validated;

/**
 * Fail-fast check of the datasource settings, so a missing env var outside docker compose produces a message
 * naming the variable instead of a Postgres authentication error. Checks are class-level
 * ({@link ValidDatabaseProperties}) so Boot's failure report never prints the password.
 */
@Validated
@ValidDatabaseProperties
@ConfigurationProperties("spring.datasource")
public record DatabaseProperties(String url, String username, String password) {

    @Override
    public String toString() {
        return "DatabaseProperties[url=****, username=****, password=****]";
    }
}

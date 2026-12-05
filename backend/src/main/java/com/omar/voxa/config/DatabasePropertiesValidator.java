package com.omar.voxa.config;

import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;
import java.util.ArrayList;
import java.util.LinkedHashSet;
import java.util.List;
import java.util.Set;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Names the env var behind each missing datasource setting. Spring's lenient placeholder binding leaves the
 * literal {@code ${DB_PASSWORD}} in place when a variable is unset, so that counts as missing too.
 */
public class DatabasePropertiesValidator implements ConstraintValidator<ValidDatabaseProperties, DatabaseProperties> {

    private static final Pattern PLACEHOLDER = Pattern.compile("\\$\\{([A-Za-z0-9_.\\-]+)");
    private static final String HINT = "Outside docker compose, export it (see .env.example).";

    static String missingMessage(String envVar, String property) {
        return envVar + " is not set (" + property + "). " + HINT;
    }

    @Override
    public boolean isValid(DatabaseProperties properties, ConstraintValidatorContext context) {
        if (properties == null) {
            return true;
        }
        List<String> problems = new ArrayList<>();
        check(properties.url(), "DB_HOST, DB_PORT or DB_NAME", "spring.datasource.url", problems);
        check(properties.username(), "DB_USERNAME", "spring.datasource.username", problems);
        check(properties.password(), "DB_PASSWORD", "spring.datasource.password", problems);
        if (problems.isEmpty()) {
            return true;
        }
        context.disableDefaultConstraintViolation();
        problems.forEach(problem -> context.buildConstraintViolationWithTemplate(problem).addConstraintViolation());
        return false;
    }

    private static void check(String value, String defaultEnvVar, String property, List<String> problems) {
        if (value == null || value.isBlank()) {
            problems.add(missingMessage(defaultEnvVar, property));
            return;
        }
        Set<String> unresolved = new LinkedHashSet<>();
        Matcher matcher = PLACEHOLDER.matcher(value);
        while (matcher.find()) {
            unresolved.add(matcher.group(1));
        }
        // e.g. url "jdbc:postgresql://${DB_HOST}:${DB_PORT}/..." in prod names exactly the unset variables.
        unresolved.forEach(envVar -> problems.add(missingMessage(envVar, property)));
    }
}

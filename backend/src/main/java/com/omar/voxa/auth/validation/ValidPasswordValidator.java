package com.omar.voxa.auth.validation;

import jakarta.validation.ConstraintValidator;
import jakarta.validation.ConstraintValidatorContext;
import java.nio.charset.StandardCharsets;
import java.util.ArrayList;
import java.util.List;
import java.util.regex.Pattern;

/** Reports each broken rule as its own message. Messages never contain the password. */
public class ValidPasswordValidator implements ConstraintValidator<ValidPassword, String> {

    static final String TOO_SHORT = "must be at least " + AuthRules.PASSWORD_MIN_CODE_POINTS + " characters";
    static final String TOO_LONG = "must be at most " + AuthRules.PASSWORD_MAX_UTF8_BYTES + " bytes";
    static final String NO_LETTER = "must contain a letter";
    static final String NO_DIGIT = "must contain a digit";

    private static final Pattern LETTER = Pattern.compile("\\p{L}");
    private static final Pattern ASCII_DIGIT = Pattern.compile("[0-9]");

    @Override
    public boolean isValid(String password, ConstraintValidatorContext context) {
        if (password == null) {
            return true;
        }
        List<String> problems = new ArrayList<>();
        if (password.codePointCount(0, password.length()) < AuthRules.PASSWORD_MIN_CODE_POINTS) {
            problems.add(TOO_SHORT);
        }
        if (password.getBytes(StandardCharsets.UTF_8).length > AuthRules.PASSWORD_MAX_UTF8_BYTES) {
            problems.add(TOO_LONG);
        }
        if (!LETTER.matcher(password).find()) {
            problems.add(NO_LETTER);
        }
        if (!ASCII_DIGIT.matcher(password).find()) {
            problems.add(NO_DIGIT);
        }
        if (problems.isEmpty()) {
            return true;
        }
        context.disableDefaultConstraintViolation();
        problems.forEach(problem -> context.buildConstraintViolationWithTemplate(problem).addConstraintViolation());
        return false;
    }
}

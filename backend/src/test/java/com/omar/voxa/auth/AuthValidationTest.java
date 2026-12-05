package com.omar.voxa.auth;

import static org.assertj.core.api.Assertions.assertThat;

import com.omar.voxa.auth.dto.LoginRequest;
import com.omar.voxa.auth.dto.RefreshRequest;
import com.omar.voxa.auth.dto.RegisterRequest;
import jakarta.validation.ConstraintViolation;
import jakarta.validation.Validation;
import jakarta.validation.Validator;
import jakarta.validation.ValidatorFactory;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.Set;
import org.junit.jupiter.api.AfterAll;
import org.junit.jupiter.api.BeforeAll;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.MethodSource;
import org.junit.jupiter.params.provider.ValueSource;

/** The §3.4 mirror cases. The app's auth_validators_test.dart asserts the same table. */
class AuthValidationTest {

    private static final String VALID_EMAIL = "omar@example.com";
    private static final String VALID_PASSWORD = "abcdefg1";
    private static final String VALID_NAME = "Omar";

    private static ValidatorFactory factory;
    private static Validator validator;

    @BeforeAll
    static void createValidator() {
        factory = Validation.buildDefaultValidatorFactory();
        validator = factory.getValidator();
    }

    @AfterAll
    static void closeValidator() {
        factory.close();
    }

    private static Set<ConstraintViolation<RegisterRequest>> violationsOf(RegisterRequest request) {
        return validator.validate(request);
    }

    private static List<String> messagesFor(Set<? extends ConstraintViolation<?>> violations, String field) {
        return violations.stream()
                .filter(violation -> violation.getPropertyPath().toString().equals(field))
                .map(ConstraintViolation::getMessage)
                .toList();
    }

    static List<String> validEmails() {
        return List.of("omar@example.com");
    }

    static List<String> invalidEmails() {
        return List.of("omar@example", "omar example.com", "", "a".repeat(243) + "@example.com");
    }

    static List<String> validPasswords() {
        return List.of("abcdefg1", "pässwörd1");
    }

    static List<String> invalidPasswords() {
        return List.of("abcdef1", "abcdefgh", "12345678", "a1" + "é".repeat(36));
    }

    static List<String> validNames() {
        return List.of("Al", "n".repeat(50), "😀😀");
    }

    static List<String> invalidNames() {
        return List.of("A", "  A  ", "n".repeat(51), "😀");
    }

    @ParameterizedTest
    @MethodSource("validEmails")
    void validEmailsPass(String email) {
        assertThat(violationsOf(new RegisterRequest(email, VALID_PASSWORD, VALID_NAME))).isEmpty();
    }

    @ParameterizedTest
    @MethodSource("invalidEmails")
    void invalidEmailsFailWithoutEchoingTheInput(String email) {
        var violations = violationsOf(new RegisterRequest(email, VALID_PASSWORD, VALID_NAME));

        assertThat(messagesFor(violations, "email")).isNotEmpty();
        assertThat(violations).hasSameSizeAs(messagesFor(violations, "email"));
        if (!email.isEmpty()) {
            assertThat(messagesFor(violations, "email")).noneMatch(message -> message.contains(email));
        }
        // The custom message replaces @Pattern's default, which would print the regex.
        assertThat(messagesFor(violations, "email")).noneMatch(message -> message.contains("^[^"));
    }

    @Test
    void emailOf255CharactersIsTooLong() {
        String email = "a".repeat(243) + "@example.com";
        assertThat(email).hasSize(255);

        assertThat(messagesFor(violationsOf(new RegisterRequest(email, VALID_PASSWORD, VALID_NAME)), "email"))
                .containsExactly("size must be between 0 and 254");
    }

    @ParameterizedTest
    @MethodSource("validPasswords")
    void validPasswordsPass(String password) {
        assertThat(violationsOf(new RegisterRequest(VALID_EMAIL, password, VALID_NAME))).isEmpty();
    }

    @ParameterizedTest
    @MethodSource("invalidPasswords")
    void invalidPasswordsFailWithoutEchoingTheInput(String password) {
        var messages = messagesFor(violationsOf(new RegisterRequest(VALID_EMAIL, password, VALID_NAME)), "password");

        assertThat(messages).isNotEmpty().noneMatch(message -> message.contains(password));
    }

    @Test
    void eachPasswordRuleHasItsOwnMessage() {
        assertThat(messagesFor(violationsOf(new RegisterRequest(VALID_EMAIL, "abcdef1", VALID_NAME)), "password"))
                .containsExactly("must be at least 8 characters");
        assertThat(messagesFor(violationsOf(new RegisterRequest(VALID_EMAIL, "abcdefgh", VALID_NAME)), "password"))
                .containsExactly("must contain a digit");
        assertThat(messagesFor(violationsOf(new RegisterRequest(VALID_EMAIL, "12345678", VALID_NAME)), "password"))
                .containsExactly("must contain a letter");
        String seventyFourBytes = "a1" + "é".repeat(36);
        assertThat(seventyFourBytes.getBytes(StandardCharsets.UTF_8)).hasSize(74);
        assertThat(messagesFor(violationsOf(new RegisterRequest(VALID_EMAIL, seventyFourBytes, VALID_NAME)), "password"))
                .containsExactly("must be at most 72 bytes");
    }

    @Test
    void passwordIsNeverTrimmed() {
        RegisterRequest request = new RegisterRequest(VALID_EMAIL, "  abcdefg1  ", VALID_NAME);

        assertThat(request.password()).isEqualTo("  abcdefg1  ");
    }

    @ParameterizedTest
    @MethodSource("validNames")
    void validNamesPass(String name) {
        assertThat(violationsOf(new RegisterRequest(VALID_EMAIL, VALID_PASSWORD, name))).isEmpty();
    }

    @ParameterizedTest
    @MethodSource("invalidNames")
    void invalidNamesFail(String name) {
        assertThat(messagesFor(violationsOf(new RegisterRequest(VALID_EMAIL, VALID_PASSWORD, name)), "displayName"))
                .containsExactly("must be between 2 and 50 characters");
    }

    @Test
    void emailAndNameAreNormalizedBeforeValidation() {
        RegisterRequest request = new RegisterRequest("  Omar@Example.COM ", VALID_PASSWORD, "  Omar  ");

        assertThat(request.email()).isEqualTo("omar@example.com");
        assertThat(request.displayName()).isEqualTo("Omar");
        assertThat(violationsOf(request)).isEmpty();
    }

    @Test
    void missingRegisterFieldsAreRequired() {
        var violations = violationsOf(new RegisterRequest(null, null, null));

        assertThat(messagesFor(violations, "email")).contains("must not be blank");
        assertThat(messagesFor(violations, "password")).contains("must not be blank");
        assertThat(messagesFor(violations, "displayName")).contains("must not be null");
    }

    @Test
    void loginOnlyRequiresBothFields() {
        assertThat(validator.validate(new LoginRequest("not-an-email", "x"))).isEmpty();
        assertThat(validator.validate(new LoginRequest(" ", ""))).hasSize(2);
    }

    @ParameterizedTest
    @ValueSource(strings = {"", "   "})
    void refreshTokenIsRequired(String token) {
        assertThat(validator.validate(new RefreshRequest(token))).hasSize(1);
    }

    @Test
    void refreshTokenOver256CharactersIsRejected() {
        assertThat(validator.validate(new RefreshRequest("t".repeat(257)))).hasSize(1);
        assertThat(validator.validate(new RefreshRequest("t".repeat(43)))).isEmpty();
    }

    @Test
    void toStringNeverContainsThePassword() {
        assertThat(new RegisterRequest(VALID_EMAIL, VALID_PASSWORD, VALID_NAME).toString()).doesNotContain(VALID_PASSWORD);
        assertThat(new LoginRequest(VALID_EMAIL, VALID_PASSWORD).toString()).doesNotContain(VALID_PASSWORD);
    }
}

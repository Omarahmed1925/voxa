package com.omar.voxa.auth;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.catchThrowableOfType;

import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.user.User;
import com.omar.voxa.user.UserRepository;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.Locale;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.dao.DataIntegrityViolationException;

/**
 * The concurrent-register path (AC1b) against real Postgres: the second insert of an email that already exists
 * in another letter case skips {@code existsByLowerEmail} and is rejected by the {@code ux_users_email_lower}
 * index. That must still map to {@code EMAIL_TAKEN}, and the email must not reach the log. Hibernate's
 * {@code SqlExceptionHelper} logs the driver message at ERROR, and with pgjdbc's default
 * {@code logServerErrorDetail=true} that message carries {@code Key (lower(email::text))=(<email>)}.
 */
@ExtendWith(OutputCaptureExtension.class)
class DuplicateEmailIntegrationTest extends PostgresIntegrationTestBase {

    private static final String BCRYPT_SHAPED_HASH = "$2a$12$" + "a".repeat(53);

    @Autowired
    private UserRepository userRepository;

    @Test
    void uniqueViolationMapsToEmailTakenWithoutLoggingTheEmail(CapturedOutput output) {
        String email = "dup-" + UUID.randomUUID() + "@example.com";
        String sameEmailOtherCase = email.toUpperCase(Locale.ROOT);
        userRepository.saveAndFlush(user(email));

        DataIntegrityViolationException thrown = catchThrowableOfType(DataIntegrityViolationException.class,
                () -> userRepository.saveAndFlush(user(sameEmailOtherCase)));

        assertThat(thrown).isNotNull();
        assertThat(AuthService.isEmailUniqueViolation(thrown)).isTrue();
        assertThat(constraintName(thrown)).isEqualTo(AuthService.EMAIL_UNIQUE_INDEX);
        // The violation was logged (so the assertions below are meaningful) ...
        assertThat(output.getAll()).contains("23505").contains(AuthService.EMAIL_UNIQUE_INDEX);
        // ... but without the server DETAIL: neither spelling of the email, nor the row.
        assertThat(output.getAll())
                .doesNotContainIgnoringCase(email)
                .doesNotContain("Key (lower(email")
                .doesNotContain("Failing row contains")
                .doesNotContain(BCRYPT_SHAPED_HASH);
        assertThat(messageChain(thrown)).doesNotContainIgnoringCase(email);
    }

    @Test
    void checkViolationOnUsersDoesNotLogTheRow(CapturedOutput output) {
        String email = "check-" + UUID.randomUUID() + "@example.com";
        // One code point: passes JPA (no bean validation on the entity) and fails ck_users_display_name_length.
        User invalid = new User(email, BCRYPT_SHAPED_HASH, "x", now());

        DataIntegrityViolationException thrown = catchThrowableOfType(DataIntegrityViolationException.class,
                () -> userRepository.saveAndFlush(invalid));

        assertThat(thrown).isNotNull();
        assertThat(AuthService.isEmailUniqueViolation(thrown)).isFalse();
        assertThat(output.getAll()).contains("ck_users_display_name_length");
        assertThat(output.getAll())
                .doesNotContainIgnoringCase(email)
                .doesNotContain("Failing row contains")
                .doesNotContain(BCRYPT_SHAPED_HASH);
    }

    private static User user(String email) {
        return new User(email, BCRYPT_SHAPED_HASH, "Dup Test", now());
    }

    private static Instant now() {
        return Instant.now().truncatedTo(ChronoUnit.MICROS);
    }

    private static String constraintName(Throwable thrown) {
        for (Throwable cause = thrown; cause != null; cause = cause.getCause()) {
            if (cause instanceof org.hibernate.exception.ConstraintViolationException violation) {
                return violation.getConstraintName();
            }
        }
        return null;
    }

    private static String messageChain(Throwable thrown) {
        StringBuilder all = new StringBuilder();
        for (Throwable cause = thrown; cause != null; cause = cause.getCause()) {
            all.append(cause.getMessage()).append('\n');
        }
        return all.toString();
    }
}

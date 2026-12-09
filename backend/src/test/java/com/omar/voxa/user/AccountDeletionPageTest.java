package com.omar.voxa.user;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatCode;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.omar.voxa.legal.AccountDeletionPageController;
import org.junit.jupiter.api.Test;
import org.springframework.mock.env.MockEnvironment;

/** Spec 008 AC24: the prod profile needs a support address; the address is HTML-escaped. */
class AccountDeletionPageTest {

    @Test
    void prodRefusesToStartWithoutASupportAddress() {
        MockEnvironment prod = new MockEnvironment();
        prod.setActiveProfiles("prod");

        assertThatThrownBy(() -> new AccountDeletionPageController("  ", prod))
                .isInstanceOf(IllegalStateException.class).hasMessageContaining("VOXA_SUPPORT_EMAIL");
        assertThatCode(() -> new AccountDeletionPageController("help@voxa.app", prod)).doesNotThrowAnyException();
        assertThatCode(() -> new AccountDeletionPageController("", new MockEnvironment())).doesNotThrowAnyException();
    }

    @Test
    void thePageStatesTheEmailPathTimeAndTheLogRetention() {
        String body = new AccountDeletionPageController("help@voxa.app", new MockEnvironment()).page().getBody();
        // Store review (Play web deletion resource): a completion time and a concrete retention for kept data.
        assertThat(body).contains("within 30 days of the request").contains("fixed amount of log")
                .contains("(50 MB)");
    }

    @Test
    void theAddressIsEscaped() {
        String body = new AccountDeletionPageController("a<b>@x.io", new MockEnvironment()).page().getBody();
        assertThat(body).contains("a&lt;b&gt;@x.io").doesNotContain("a<b>@x.io");
    }
}

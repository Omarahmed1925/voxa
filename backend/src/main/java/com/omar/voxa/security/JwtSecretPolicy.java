package com.omar.voxa.security;

import java.util.Locale;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.core.env.Environment;

/**
 * Profile-dependent check of the JWT secret. The {@code .env.example} placeholder is long enough to pass
 * {@link JwtProperties} validation, so it is accepted only in the dev profile (zero-edit local setup) and
 * refused everywhere else. Messages never contain the secret.
 */
final class JwtSecretPolicy {

    private static final Logger log = LoggerFactory.getLogger(JwtSecretPolicy.class);

    static final String ENV_EXAMPLE_PLACEHOLDER = "change-me-to-a-long-random-string";
    static final String PROD_REFUSAL = "JWT_SECRET is the .env.example placeholder; the prod profile refuses it.";
    static final String NON_DEV_REFUSAL =
            "JWT_SECRET is the .env.example placeholder; only the dev profile accepts it.";
    static final String DEV_WARNING = "JWT_SECRET is the .env.example placeholder - local development only.";

    private JwtSecretPolicy() {
    }

    static boolean isPlaceholder(String secret) {
        return secret != null && (secret.equals(ENV_EXAMPLE_PLACEHOLDER)
                || secret.toLowerCase(Locale.ROOT).contains("change-me"));
    }

    /** @throws IllegalStateException the placeholder is used outside the dev profile */
    static void enforce(String secret, Environment environment) {
        if (!isPlaceholder(secret)) {
            return;
        }
        if (environment.matchesProfiles("prod")) {
            throw new IllegalStateException(PROD_REFUSAL);
        }
        if (environment.matchesProfiles("dev")) {
            log.warn(DEV_WARNING);
            return;
        }
        throw new IllegalStateException(NON_DEV_REFUSAL);
    }
}

package com.omar.voxa.security;

import java.util.UUID;

/** Outcome of checking an access token. Carries no token text or parser messages. */
public sealed interface AccessTokenResult {

    record Valid(UUID userId) implements AccessTokenResult {
    }

    record Expired() implements AccessTokenResult {
    }

    record Invalid() implements AccessTokenResult {
    }
}

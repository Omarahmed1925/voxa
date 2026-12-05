package com.omar.voxa.support;

import java.time.Instant;

/** Fixed values shared by tests. TEST-ONLY: none of these is ever used outside src/test. */
public final class TestSecrets {

    /** Test-only HS256 secret (42 bytes). */
    public static final String JWT_SECRET = "test-only-jwt-secret-not-for-real-use-0042";

    /** For {@code @TestPropertySource(properties = ...)}; there is deliberately no test application.yml. */
    public static final String JWT_SECRET_PROPERTY = "voxa.jwt.secret=" + JWT_SECRET;

    /** The fixed clock of the web slice tests. */
    public static final Instant FIXED_NOW = Instant.parse("2026-12-05T21:30:00.123Z");

    private TestSecrets() {
    }
}

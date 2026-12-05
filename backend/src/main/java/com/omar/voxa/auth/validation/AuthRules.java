package com.omar.voxa.auth.validation;

/**
 * Input rules for registration and login. Mirrored exactly in the app's {@code core/validation/auth_rules.dart};
 * change both together.
 */
public final class AuthRules {

    /** Applied after strip + lower-case. Deliberately simple and identical on both sides (not {@code @Email}). */
    public static final String EMAIL_PATTERN = "^[^\\s@]+@[^\\s@]+\\.[^\\s@]+$";
    public static final int EMAIL_MAX_LENGTH = 254;

    /** Counted in Unicode code points, so "pässwörd1" is 9 characters. */
    public static final int PASSWORD_MIN_CODE_POINTS = 8;
    /** BCrypt only reads the first 72 bytes; Spring Security rejects longer input. */
    public static final int PASSWORD_MAX_UTF8_BYTES = 72;

    /** Code points after strip; matches Postgres {@code char_length} in the users check constraint. */
    public static final int DISPLAY_NAME_MIN_CODE_POINTS = 2;
    public static final int DISPLAY_NAME_MAX_CODE_POINTS = 50;

    /** Refresh tokens are 43 characters; the cap only stops oversized input. */
    public static final int REFRESH_TOKEN_MAX_LENGTH = 256;

    private AuthRules() {
    }
}

package com.omar.voxa.security;

import java.util.UUID;

/**
 * Whether the user of a validly signed access token still exists (spec 008 AC22): a token issued before account
 * deletion must be refused at once, not when it expires.
 */
@FunctionalInterface
public interface ActiveUserCheck {

    boolean isActive(UUID userId);
}

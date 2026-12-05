package com.omar.voxa.security;

import java.util.UUID;

/** Principal of a request with a valid access token. Controllers receive it via {@code @AuthenticationPrincipal}. */
public record AuthenticatedUser(UUID id) {
}

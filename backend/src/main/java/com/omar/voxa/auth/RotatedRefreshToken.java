package com.omar.voxa.auth;

import java.util.UUID;

/** Result of a successful rotation: the token owner and the new raw refresh token (returned to the client once). */
public record RotatedRefreshToken(UUID userId, String refreshToken) {

    @Override
    public String toString() {
        return "RotatedRefreshToken[userId=" + userId + ", refreshToken=****]";
    }
}

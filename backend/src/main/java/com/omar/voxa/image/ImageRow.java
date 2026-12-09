package com.omar.voxa.image;

import java.time.Instant;
import java.util.UUID;

/** One Gallery row: the image and the prompt of its assistant message (user data, never logged). */
public record ImageRow(UUID id, UUID conversationId, String prompt, Instant createdAt) {

    @Override
    public String toString() {
        return "ImageRow[id=" + id + "]";
    }
}

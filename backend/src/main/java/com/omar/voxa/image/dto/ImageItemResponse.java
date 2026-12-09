package com.omar.voxa.image.dto;

import com.omar.voxa.image.Image;
import com.omar.voxa.image.ImageRow;
import io.swagger.v3.oas.annotations.media.Schema;
import java.time.Instant;
import java.util.UUID;

@Schema(description = "A generated image of the signed-in user")
public record ImageItemResponse(
        UUID id,
        @Schema(description = "Relative path of the bytes (needs the access token)",
                example = "/api/v1/images/3f1c9a52-7d0e-4b6a-9c21-5e8f0a1b2c3d") String url,
        UUID conversationId,
        @Schema(description = "The prompt the image was made from") String prompt,
        Instant createdAt) {

    public static ImageItemResponse from(ImageRow row) {
        return new ImageItemResponse(row.id(), Image.url(row.id()), row.conversationId(), row.prompt(),
                row.createdAt());
    }

    @Override
    public String toString() {
        return "ImageItemResponse[id=" + id + "]";
    }
}

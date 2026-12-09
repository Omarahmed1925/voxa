package com.omar.voxa.common.error;

/** {@code voxa.image-generation-enabled} is false: 503 without Retry-After, before any AI call or write. */
public class ImageGenerationDisabledException extends ApiException {

    public ImageGenerationDisabledException() {
        super(ErrorCode.IMAGE_GENERATION_DISABLED);
    }
}

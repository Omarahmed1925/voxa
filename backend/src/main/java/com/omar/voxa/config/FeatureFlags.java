package com.omar.voxa.config;

import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/**
 * Server-side switches the app reads from {@code GET /api/v1/me/usage}. {@code IMAGE_GENERATION_ENABLED} defaults to
 * false: images need a billing-enabled Gemini key and there are no daily limits until stage 8.
 */
@Component
public class FeatureFlags {

    private final boolean imageGenerationEnabled;

    public FeatureFlags(@Value("${voxa.image-generation-enabled:false}") boolean imageGenerationEnabled) {
        this.imageGenerationEnabled = imageGenerationEnabled;
    }

    public boolean imageGenerationEnabled() {
        return imageGenerationEnabled;
    }
}

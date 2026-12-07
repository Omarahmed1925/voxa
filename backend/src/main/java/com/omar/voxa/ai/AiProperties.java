package com.omar.voxa.ai;

import java.time.Duration;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * {@code voxa.gemini.*}. The key and model come only from the environment (GEMINI_API_KEY, GEMINI_CHAT_MODEL);
 * blank or TODO values leave the provider unconfigured (every call answers AI_PROVIDER_ERROR, the app still
 * starts). Never log the key.
 */
@ConfigurationProperties("voxa.gemini")
public record AiProperties(
        String apiKey,
        String chatModel,
        String imageModel,
        @DefaultValue("https://generativelanguage.googleapis.com") String baseUrl,
        @DefaultValue("PT5S") Duration connectTimeout,
        @DefaultValue("PT30S") Duration chatTimeout,
        @DefaultValue("PT0.5S") Duration retryBackoff,
        @DefaultValue("1000") int maxOutputTokens) {

    public boolean configured() {
        return usable(apiKey) && usable(chatModel);
    }

    private static boolean usable(String value) {
        return value != null && !value.isBlank() && !value.startsWith("TODO");
    }

    @Override
    public String toString() {
        return "AiProperties[apiKey=****, chatModel=" + chatModel + ", baseUrl=" + baseUrl + "]";
    }
}

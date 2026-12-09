package com.omar.voxa.ai;

import java.time.Duration;
import org.springframework.util.unit.DataSize;
import org.springframework.boot.context.properties.ConfigurationProperties;
import org.springframework.boot.context.properties.bind.ConstructorBinding;
import org.springframework.boot.context.properties.bind.DefaultValue;

/**
 * {@code voxa.gemini.*}. The key and models come only from the environment (GEMINI_API_KEY, GEMINI_CHAT_MODEL,
 * GEMINI_IMAGE_MODEL, GEMINI_INTENT_MODEL); blank or TODO values leave that call unconfigured (it answers
 * AI_PROVIDER_ERROR, the app still starts). Never log the key.
 *
 * @param apiVersion          path segment of every call: {@code v1beta} (used) or {@code v1} (research 007 section 1)
 * @param imageTimeout        read timeout of one image call (spec 007 AC17)
 * @param imageSize           {@code imageConfig.imageSize}; "1K" keeps the base64 well under Jackson's string limit
 * @param imageAspectRatio    {@code imageConfig.aspectRatio}; sent explicitly for a predictable Gallery grid
 * @param intentModel         the /assist classifier; blank falls back to the chat model
 * @param intentMaxOutputTokens small, but not so small that a thinking model spends it all (research section 2)
 * @param intentTimeout       read timeout of the classification call (a one-word answer); on timeout /assist falls back
 *                            to text, and it keeps an image turn well inside {@code voxa.chat.stream.image-deadline}
 * @param maxImageBytes       the provider's base64 is rejected before decoding when it cannot fit this (the same
 *                            MAX_IMAGE_BYTES as {@code voxa.storage.max-image-bytes}, which checks the decoded bytes)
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
        @DefaultValue("1000") int maxOutputTokens,
        @DefaultValue("v1beta") String apiVersion,
        @DefaultValue("PT60S") Duration imageTimeout,
        @DefaultValue("1K") String imageSize,
        @DefaultValue("1:1") String imageAspectRatio,
        String intentModel,
        @DefaultValue("256") int intentMaxOutputTokens,
        @DefaultValue("PT10S") Duration intentTimeout,
        @DefaultValue("8MB") DataSize maxImageBytes) {

    @ConstructorBinding
    public AiProperties {
        apiVersion = apiVersion == null || apiVersion.isBlank() ? "v1beta" : apiVersion.strip();
        imageTimeout = imageTimeout == null ? Duration.ofSeconds(60) : imageTimeout;
        imageSize = imageSize == null || imageSize.isBlank() ? "1K" : imageSize;
        imageAspectRatio = imageAspectRatio == null || imageAspectRatio.isBlank() ? "1:1" : imageAspectRatio;
        intentMaxOutputTokens = intentMaxOutputTokens <= 0 ? 256 : intentMaxOutputTokens;
        intentTimeout = intentTimeout == null ? Duration.ofSeconds(10) : intentTimeout;
        maxImageBytes = maxImageBytes == null ? DataSize.ofMegabytes(8) : maxImageBytes;
    }

    /** The chat-only shape of jobs 004-006 (tests); the image and intent settings take their defaults. */
    public AiProperties(String apiKey, String chatModel, String imageModel, String baseUrl, Duration connectTimeout,
            Duration chatTimeout, Duration retryBackoff, int maxOutputTokens) {
        this(apiKey, chatModel, imageModel, baseUrl, connectTimeout, chatTimeout, retryBackoff, maxOutputTokens,
                "v1beta", Duration.ofSeconds(60), "1K", "1:1", null, 256, Duration.ofSeconds(10),
                DataSize.ofMegabytes(8));
    }

    public boolean configured() {
        return usable(apiKey) && usable(chatModel);
    }

    public boolean imageConfigured() {
        return usable(apiKey) && usable(imageModel);
    }

    /** The classifier model: GEMINI_INTENT_MODEL, else the chat model. */
    public String effectiveIntentModel() {
        return usable(intentModel) ? intentModel : chatModel;
    }

    public boolean intentConfigured() {
        return usable(apiKey) && usable(effectiveIntentModel());
    }

    private static boolean usable(String value) {
        return value != null && !value.isBlank() && !value.startsWith("TODO");
    }

    @Override
    public String toString() {
        return "AiProperties[apiKey=****, chatModel=" + chatModel + ", imageModel=" + imageModel + ", intentModel="
                + effectiveIntentModel() + ", baseUrl=" + baseUrl + ", apiVersion=" + apiVersion + "]";
    }
}

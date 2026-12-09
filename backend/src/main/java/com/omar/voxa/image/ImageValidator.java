package com.omar.voxa.image;

import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.ai.GeneratedImage;
import com.omar.voxa.storage.StorageProperties;
import org.springframework.stereotype.Component;

/**
 * Spec 007 AC5: the decoded bytes are checked before anything is stored. Empty, over {@code voxa.storage
 * .max-image-bytes}, or not PNG / JPEG / WebP by magic bytes (SVG, HTML, ...) is 502 AI_PROVIDER_ERROR.
 */
@Component
public class ImageValidator {

    private final long maxBytes;

    public ImageValidator(StorageProperties properties) {
        this.maxBytes = properties.maxImageBytes().toBytes();
    }

    public ValidatedImage validate(GeneratedImage image) {
        byte[] bytes = image == null ? null : image.bytes();
        if (bytes == null || bytes.length == 0) {
            throw new AiProviderErrorException("image_empty");
        }
        if (bytes.length > maxBytes) {
            throw new AiProviderErrorException("image_too_large");
        }
        ImageFormat format = ImageFormat.detect(bytes)
                .orElseThrow(() -> new AiProviderErrorException("image_type_rejected"));
        return new ValidatedImage(bytes, format);
    }
}

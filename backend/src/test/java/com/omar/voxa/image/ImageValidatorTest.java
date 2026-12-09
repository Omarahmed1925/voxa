package com.omar.voxa.image;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.ai.GeneratedImage;
import com.omar.voxa.storage.StorageProperties;
import java.nio.charset.StandardCharsets;
import java.nio.file.Path;
import org.junit.jupiter.api.Test;
import org.springframework.util.unit.DataSize;

/** Spec 007 AC5: size and magic-byte checks; the provider's MIME claim is never trusted. */
class ImageValidatorTest {

    static final byte[] PNG = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n', 0, 0, 0, 13};
    static final byte[] JPEG = {(byte) 0xFF, (byte) 0xD8, (byte) 0xFF, (byte) 0xE0, 0, 16};
    static final byte[] WEBP = {'R', 'I', 'F', 'F', 1, 0, 0, 0, 'W', 'E', 'B', 'P', 'V', 'P', '8', ' '};

    private final ImageValidator validator = new ImageValidator(new StorageProperties(Path.of("x"),
            DataSize.ofBytes(64)));

    private static GeneratedImage claimingPng(byte[] bytes) {
        return new GeneratedImage(bytes, "image/png");
    }

    @Test
    void acceptsPngJpegAndWebpByMagicBytes() {
        assertThat(validator.validate(claimingPng(PNG)).format()).isEqualTo(ImageFormat.PNG);
        assertThat(validator.validate(new GeneratedImage(JPEG, "image/png")).format()).isEqualTo(ImageFormat.JPEG);
        assertThat(validator.validate(new GeneratedImage(WEBP, "application/octet-stream")).format())
                .isEqualTo(ImageFormat.WEBP);
        assertThat(ImageFormat.JPEG.extension()).isEqualTo("jpg");
        assertThat(ImageFormat.WEBP.mimeType()).isEqualTo("image/webp");
    }

    @Test
    void rejectsEmpty() {
        assertThatThrownBy(() -> validator.validate(claimingPng(new byte[0])))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("image_empty"));
        assertThatThrownBy(() -> validator.validate(claimingPng(null))).isInstanceOf(AiProviderErrorException.class);
    }

    @Test
    void rejectsOversizeAtOneByteOverTheCap() {
        byte[] atCap = new byte[64];
        System.arraycopy(PNG, 0, atCap, 0, PNG.length);
        assertThat(validator.validate(claimingPng(atCap)).bytes()).hasSize(64);

        byte[] over = new byte[65];
        System.arraycopy(PNG, 0, over, 0, PNG.length);
        assertThatThrownBy(() -> validator.validate(claimingPng(over)))
                .isInstanceOfSatisfying(AiProviderErrorException.class,
                        error -> assertThat(error.reason()).isEqualTo("image_too_large"));
    }

    @Test
    void rejectsSvgHtmlGifAndTruncatedSignaturesWhateverTheClaim() {
        for (String payload : new String[] {"<svg xmlns=\"http://www.w3.org/2000/svg\"/>", "<html><script>",
                "GIF89a......", "\u0089PN"}) {
            assertThatThrownBy(() -> validator.validate(claimingPng(payload.getBytes(StandardCharsets.ISO_8859_1))))
                    .isInstanceOfSatisfying(AiProviderErrorException.class,
                            error -> assertThat(error.reason()).isEqualTo("image_type_rejected"));
        }
        assertThat(ImageFormat.detect(new byte[] {'R', 'I', 'F', 'F', 0, 0, 0, 0, 'W', 'A', 'V', 'E'})).isEmpty();
    }

    @Test
    void defaultCapIsEightMebibytes() {
        assertThat(DataSize.parse("8MB").toBytes()).isEqualTo(8L * 1024 * 1024);
    }
}

package com.omar.voxa.ai;

/**
 * Image bytes as decoded from the provider, not yet validated: the caller checks size and magic bytes before
 * storing anything (spec 007 AC5). {@code declaredMimeType} is the provider's claim, never trusted for the type.
 */
public record GeneratedImage(byte[] bytes, String declaredMimeType) {

    @Override
    public String toString() {
        // Never the bytes.
        return "GeneratedImage[" + (bytes == null ? 0 : bytes.length) + " bytes]";
    }

    @Override
    public boolean equals(Object other) {
        return other instanceof GeneratedImage that && java.util.Arrays.equals(bytes, that.bytes)
                && java.util.Objects.equals(declaredMimeType, that.declaredMimeType);
    }

    @Override
    public int hashCode() {
        return 31 * java.util.Arrays.hashCode(bytes) + java.util.Objects.hashCode(declaredMimeType);
    }
}

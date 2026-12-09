package com.omar.voxa.image;

/** Provider bytes that passed {@link ImageValidator}: non-empty, within the size cap, an allowed type. */
public record ValidatedImage(byte[] bytes, ImageFormat format) {

    @Override
    public String toString() {
        return "ValidatedImage[" + format + ", " + bytes.length + " bytes]";
    }

    @Override
    public boolean equals(Object other) {
        return other instanceof ValidatedImage that && format == that.format
                && java.util.Arrays.equals(bytes, that.bytes);
    }

    @Override
    public int hashCode() {
        return 31 * java.util.Arrays.hashCode(bytes) + format.hashCode();
    }
}

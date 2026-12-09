package com.omar.voxa.usage;

/** What a counted call consumes. The column names are fixed here, never built from input. */
public enum UsageKind {
    CHAT("chat_count"),
    IMAGE("image_count");

    private final String column;

    UsageKind(String column) {
        this.column = column;
    }

    String column() {
        return column;
    }
}

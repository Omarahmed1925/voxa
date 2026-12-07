package com.omar.voxa.message;

/** Limits shared by the DTOs, the service and the docs. The database CHECK (V4) allows up to 8000 code points. */
public final class MessageRules {

    /** User input limit, in code points. */
    public static final int CONTENT_MAX_CODE_POINTS = 4000;
    /** Stored limit (V4 CHECK); longer assistant replies are truncated to it. */
    public static final int STORED_MAX_CODE_POINTS = 8000;

    public static final int DEFAULT_PAGE_SIZE = 30;
    public static final int MAX_PAGE_SIZE = 50;

    /** Messages sent to the AI provider, including the new user message. */
    public static final int CONTEXT_WINDOW = 20;

    /** No control characters except newline and tab. */
    public static final String NO_CONTROL_EXCEPT_NEWLINE_TAB = "[\\n\\t\\P{Cc}]*";

    private MessageRules() {
    }
}

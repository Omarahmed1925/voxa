package com.omar.voxa.conversation;

/** Title rules shared by the DTOs, the entity and the docs. The database CHECK mirrors them (V3). */
public final class ConversationRules {

    public static final int TITLE_MAX_CODE_POINTS = 100;
    public static final String DEFAULT_TITLE = "New chat";

    /** No Unicode control characters (Cc: C0, DEL, C1), so titles stay single-line and printable. */
    public static final String NO_CONTROL_CHARACTERS = "\\P{Cc}*";

    public static final int DEFAULT_PAGE_SIZE = 20;
    public static final int MAX_PAGE_SIZE = 50;

    private ConversationRules() {
    }
}

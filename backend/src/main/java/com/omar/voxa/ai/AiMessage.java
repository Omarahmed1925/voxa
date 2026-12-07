package com.omar.voxa.ai;

/** One turn sent to the AI provider. Provider-neutral: no Gemini types leave this package. */
public record AiMessage(Role role, String text) {

    public enum Role {
        USER,
        ASSISTANT
    }

    @Override
    public String toString() {
        // No content in logs.
        return "AiMessage[role=" + role + "]";
    }
}

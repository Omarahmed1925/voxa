package com.omar.voxa.ai;

import java.util.List;
import org.springframework.context.annotation.Primary;
import org.springframework.context.annotation.Profile;
import org.springframework.stereotype.Component;

/**
 * Local screenshots and demos without a Gemini key: active only with the {@code dev-fake-ai} profile, and never
 * together with {@code prod}. Returns canned text; never calls out.
 */
@Component
@Primary
@Profile("dev-fake-ai & !prod")
public class DevFakeAiProvider implements AiProvider {

    static final String REPLY = "This is a sample reply from the local fake assistant. "
            + "Set GEMINI_API_KEY to get real answers.";

    /** Long enough to see the client's "thinking" state on a device. */
    static final long DELAY_MS = 3000;

    @Override
    public String chat(String systemPrompt, List<AiMessage> history) {
        try {
            Thread.sleep(DELAY_MS);
        } catch (InterruptedException ex) {
            Thread.currentThread().interrupt();
        }
        return REPLY;
    }
}

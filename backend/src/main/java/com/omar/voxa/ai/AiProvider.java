package com.omar.voxa.ai;

import java.util.List;

/** A chat model. Implementations never log prompts or replies. */
public interface AiProvider {

    /**
     * @param systemPrompt the persona
     * @param history      chronological, first element role USER, last element the new user message
     * @return the reply text, never blank
     * @throws AiProviderBusyException  the provider is rate limited or overloaded (maps to 503)
     * @throws AiProviderErrorException any other failure: upstream error, timeout, blocked or empty answer,
     *                                  not configured (maps to 502)
     */
    String chat(String systemPrompt, List<AiMessage> history);
}

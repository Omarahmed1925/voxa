package com.omar.voxa.ai;

import java.util.List;
import java.util.function.Consumer;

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

    /**
     * The same reply, streamed. Blocks the calling thread until the reply is complete; the caller runs it on its
     * own bounded executor, never on a request or event-loop thread.
     *
     * <p>Cancellation: interrupting the calling thread cancels the upstream call promptly. If {@code onDelta}
     * throws, the upstream call is cancelled and that exception is rethrown unchanged.
     *
     * @param onDelta called on the calling thread, in order, once per provider chunk with its text; never with an
     *                empty string
     * @return the whole reply (the concatenated deltas, stripped), never blank
     * @throws AiProviderBusyException  as {@link #chat}
     * @throws AiProviderErrorException as {@link #chat}, plus a mid-stream upstream error, a blocked or non-STOP
     *                                  finish after partial text, an idle gap longer than the read timeout, or
     *                                  cancellation. Never retried once a delta has been delivered.
     */
    String stream(String systemPrompt, List<AiMessage> history, Consumer<String> onDelta);
}

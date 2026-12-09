package com.omar.voxa.ai;

import java.util.List;
import java.util.function.Consumer;

/** A chat, image and intent model. Implementations never log prompts, replies or image bytes. */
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

    /**
     * One image for {@code prompt} (spec 007). Not streamed, a 60 s read timeout, one retry on 5xx only.
     *
     * @return the decoded bytes of the provider's image, not yet validated (the caller checks size and type)
     * @throws AiProviderBusyException  429 (no retry)
     * @throws AiProviderErrorException not configured, timeout, a safety block, no image in the answer, bad base64,
     *                                  any other upstream failure
     */
    GeneratedImage generateImage(String prompt);

    /**
     * One short classification call: {@code instruction} as the system prompt, {@code userMessage} as the only
     * input, a small output cap, the chat timeout and no retry.
     *
     * @return the model's label, untrusted (the caller compares it with a fixed set and never stores or returns it)
     * @throws AiProviderException any failure; the caller falls back to text
     */
    String classifyIntent(String instruction, String userMessage);
}

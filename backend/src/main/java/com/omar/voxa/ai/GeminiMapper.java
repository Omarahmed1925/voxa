package com.omar.voxa.ai;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.fasterxml.jackson.databind.node.ArrayNode;
import com.fasterxml.jackson.databind.node.ObjectNode;
import java.time.Duration;
import java.util.List;
import java.util.Optional;
import java.util.regex.Matcher;
import java.util.regex.Pattern;

/**
 * Maps between {@link AiMessage} and the Gemini {@code generateContent} JSON. Gemini types never leave this
 * package. Shapes verified against the official docs on 2026-12-07, see
 * {@code factory/004-voxa-chat/research/gemini-api.md} (sections 2-4):
 * <ul>
 *   <li>Request: {@code {"systemInstruction":{"parts":[{"text":...}]},"contents":[{"role":"user"|"model",
 *       "parts":[{"text":...}]}],"generationConfig":{"maxOutputTokens":N}}} (camelCase, as in the API
 *       reference). No temperature/topP/thinkingConfig: newer models ignore or reject them (research section 2).</li>
 *   <li>Reply: {@code candidates[0].content.parts[*].text} concatenated. {@code promptFeedback.blockReason}
 *       arrives as HTTP 200 with no candidates; any finishReason other than STOP / MAX_TOKENS (SAFETY,
 *       BLOCKLIST, PROHIBITED_CONTENT, SPII, OTHER, unknown values, ...) is a failure.</li>
 *   <li>Errors: {@code {"error":{code,message,status,details[]}}}; {@code retryDelay} in details is not
 *       documented, so it is read best-effort only.</li>
 * </ul>
 */
final class GeminiMapper {

    private static final Pattern SECONDS = Pattern.compile("^(\\d+(?:\\.\\d+)?)s$");

    private final ObjectMapper objectMapper;

    GeminiMapper(ObjectMapper objectMapper) {
        this.objectMapper = objectMapper;
    }

    ObjectNode toRequest(String systemPrompt, List<AiMessage> history, int maxOutputTokens) {
        ObjectNode body = objectMapper.createObjectNode();
        body.putObject("systemInstruction").putArray("parts").addObject().put("text", systemPrompt);
        ArrayNode contents = body.putArray("contents");
        for (AiMessage message : history) {
            ObjectNode content = contents.addObject();
            content.put("role", message.role() == AiMessage.Role.USER ? "user" : "model");
            content.putArray("parts").addObject().put("text", message.text());
        }
        body.putObject("generationConfig").put("maxOutputTokens", maxOutputTokens);
        return body;
    }

    /**
     * @return the reply text
     * @throws AiProviderErrorException no candidates, blocked prompt, a non-text finish (SAFETY and the like),
     *                                  or empty text
     */
    String fromResponse(JsonNode response) {
        if (response == null || !response.isObject()) {
            throw new AiProviderErrorException("malformed_response");
        }
        if (response.path("promptFeedback").hasNonNull("blockReason")) {
            throw new AiProviderErrorException("prompt_blocked");
        }
        JsonNode candidate = response.path("candidates").path(0);
        if (candidate.isMissingNode() || !candidate.isObject()) {
            throw new AiProviderErrorException("no_candidates");
        }
        String finishReason = candidate.path("finishReason").asText("");
        if (!finishReason.isEmpty() && !"STOP".equals(finishReason) && !"MAX_TOKENS".equals(finishReason)) {
            throw new AiProviderErrorException("finish_" + finishReason.toLowerCase(java.util.Locale.ROOT));
        }
        StringBuilder text = new StringBuilder();
        for (JsonNode part : candidate.path("content").path("parts")) {
            if (part.path("text").isTextual() && !part.path("thought").asBoolean(false)) {
                text.append(part.path("text").asText());
            }
        }
        String reply = text.toString().strip();
        if (reply.isEmpty()) {
            throw new AiProviderErrorException("empty_reply");
        }
        return reply;
    }

    /** One {@code streamGenerateContent?alt=sse} data payload: its text (may be empty), or an upstream error code. */
    record StreamChunk(String text, int errorCode) {

        boolean isError() {
            return errorCode != 0;
        }
    }

    /**
     * A partial {@code GenerateContentResponse} of the stream (research 006 section 1). Unlike
     * {@link #fromResponse} an empty text is fine (a chunk may carry only usage or the finish), {@code CONTINUATION}
     * is a normal end, and {@code {"error":{"code":...}}} chunks are returned, not thrown, so the caller can tell
     * busy from error and whether a retry is still allowed.
     *
     * @throws AiProviderErrorException a blocked prompt or a finish other than STOP / MAX_TOKENS / CONTINUATION
     */
    StreamChunk fromStreamChunk(JsonNode chunk) {
        if (chunk == null || !chunk.isObject()) {
            throw new AiProviderErrorException("malformed_response");
        }
        JsonNode error = chunk.path("error");
        if (error.isObject()) {
            int code = error.path("code").asInt(500);
            return new StreamChunk("", code < 400 || code > 599 ? 500 : code);
        }
        if (chunk.path("promptFeedback").hasNonNull("blockReason")) {
            throw new AiProviderErrorException("prompt_blocked");
        }
        JsonNode candidate = chunk.path("candidates").path(0);
        if (!candidate.isObject()) {
            return new StreamChunk("", 0);
        }
        String finishReason = candidate.path("finishReason").asText("");
        if (!finishReason.isEmpty() && !"STOP".equals(finishReason) && !"MAX_TOKENS".equals(finishReason)
                && !"CONTINUATION".equals(finishReason)) {
            throw new AiProviderErrorException("finish_" + finishReason.toLowerCase(java.util.Locale.ROOT));
        }
        StringBuilder text = new StringBuilder();
        for (JsonNode part : candidate.path("content").path("parts")) {
            if (part.path("text").isTextual() && !part.path("thought").asBoolean(false)) {
                text.append(part.path("text").asText());
            }
        }
        return new StreamChunk(text.toString(), 0);
    }

    /**
     * Best-effort retry hint of a 429 body: {@code error.details[*].retryDelay} (e.g. "17s"). Not in the official
     * docs (research section 4), so absence is normal and callers fall back to a default.
     */
    Optional<Duration> retryDelay(JsonNode errorBody) {
        if (errorBody == null) {
            return Optional.empty();
        }
        for (JsonNode detail : errorBody.path("error").path("details")) {
            Matcher matcher = SECONDS.matcher(detail.path("retryDelay").asText(""));
            if (matcher.matches()) {
                return Optional.of(Duration.ofMillis(Math.round(Double.parseDouble(matcher.group(1)) * 1000)));
            }
        }
        return Optional.empty();
    }

}

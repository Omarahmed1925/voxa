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

    /**
     * Image request (research 007 section 1): the prompt as the only user turn, {@code responseModalities} TEXT and
     * IMAGE, and {@code imageConfig} with an explicit aspect ratio and size. No system instruction.
     */
    ObjectNode toImageRequest(String prompt, String aspectRatio, String imageSize) {
        ObjectNode body = objectMapper.createObjectNode();
        ObjectNode content = body.putArray("contents").addObject();
        content.put("role", "user");
        content.putArray("parts").addObject().put("text", prompt);
        ObjectNode config = body.putObject("generationConfig");
        config.putArray("responseModalities").add("TEXT").add("IMAGE");
        config.putObject("imageConfig").put("aspectRatio", aspectRatio).put("imageSize", imageSize);
        return body;
    }

    /** An inline image part: the provider's MIME claim and the base64 data, both unverified. */
    record InlineImage(String mimeType, String base64) {
        @Override
        public String toString() {
            return "InlineImage[" + mimeType + ", " + (base64 == null ? 0 : base64.length()) + " chars]";
        }
    }

    /**
     * The image of an image response: the last non-thought part with {@code inlineData} of an {@code image/*} type.
     * A blocked prompt ({@code promptFeedback.blockReason}, HTTP 200), any finish other than STOP (IMAGE_SAFETY,
     * IMAGE_PROHIBITED_CONTENT, IMAGE_OTHER, IMAGE_RECITATION, NO_IMAGE, SAFETY, ...), or no image part is a typed
     * failure with a fixed label.
     *
     * @throws AiProviderErrorException as above
     */
    InlineImage fromImageResponse(JsonNode response) {
        if (response == null || !response.isObject()) {
            throw new AiProviderErrorException("malformed_response");
        }
        if (response.path("promptFeedback").hasNonNull("blockReason")) {
            throw new AiProviderErrorException("prompt_blocked");
        }
        JsonNode candidate = response.path("candidates").path(0);
        if (!candidate.isObject()) {
            throw new AiProviderErrorException("no_candidates");
        }
        String finishReason = candidate.path("finishReason").asText("");
        if (!finishReason.isEmpty() && !"STOP".equals(finishReason)) {
            throw new AiProviderErrorException("finish_" + finishReason.toLowerCase(java.util.Locale.ROOT));
        }
        InlineImage found = null;
        for (JsonNode part : candidate.path("content").path("parts")) {
            if (part.path("thought").asBoolean(false)) {
                continue;
            }
            JsonNode inline = part.path("inlineData");
            String mime = inline.path("mimeType").asText("");
            JsonNode data = inline.path("data");
            if (mime.startsWith("image/") && data.isTextual() && !data.asText().isEmpty()) {
                found = new InlineImage(mime, data.asText());
            }
        }
        if (found == null) {
            throw new AiProviderErrorException("no_image");
        }
        return found;
    }

    /** The structured-output schema of the classifier (research 007 section 2). */
    static final String INTENT_FIELD = "intent";

    /**
     * Classification request: the instruction as {@code systemInstruction}, the user text alone in {@code contents},
     * a small output cap, and a JSON enum schema ({@code responseMimeType} + {@code responseJsonSchema}).
     */
    ObjectNode toIntentRequest(String instruction, String userMessage, int maxOutputTokens) {
        ObjectNode body = objectMapper.createObjectNode();
        body.putObject("systemInstruction").putArray("parts").addObject().put("text", instruction);
        ObjectNode content = body.putArray("contents").addObject();
        content.put("role", "user");
        content.putArray("parts").addObject().put("text", userMessage);
        ObjectNode config = body.putObject("generationConfig");
        config.put("maxOutputTokens", maxOutputTokens);
        config.put("responseMimeType", "application/json");
        ObjectNode schema = config.putObject("responseJsonSchema");
        schema.put("type", "object");
        schema.putObject("properties").putObject(INTENT_FIELD).put("type", "string")
                .putArray("enum").add("TEXT").add("IMAGE");
        schema.putArray("required").add(INTENT_FIELD);
        return body;
    }

    /**
     * The classifier's label: {@code intent} of the JSON reply, or the whole reply text when it is not that JSON
     * object. Untrusted: the caller validates it against a fixed set.
     */
    String intentLabel(JsonNode response) {
        String text = fromResponse(response);
        try {
            JsonNode parsed = objectMapper.readTree(text);
            if (parsed != null && parsed.isObject() && parsed.path(INTENT_FIELD).isTextual()) {
                return parsed.path(INTENT_FIELD).asText();
            }
        } catch (java.io.IOException ex) {
            // Not JSON: the plain text is the label.
        }
        return text;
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

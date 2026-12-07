package com.omar.voxa.ai;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.time.Duration;
import java.util.List;
import org.junit.jupiter.params.ParameterizedTest;
import org.junit.jupiter.params.provider.ValueSource;
import org.junit.jupiter.api.Test;

class GeminiMapperTest {

    private final ObjectMapper objectMapper = new ObjectMapper();
    private final GeminiMapper mapper = new GeminiMapper(objectMapper);

    private JsonNode fixture(String name) throws Exception {
        return objectMapper.readTree(GeminiFixtures.read(name));
    }

    @Test
    void serializesTheDocumentedMultiTurnRequest() throws Exception {
        JsonNode request = mapper.toRequest("You are Voxa, a helpful assistant.", List.of(
                new AiMessage(AiMessage.Role.USER, "Hello"),
                new AiMessage(AiMessage.Role.ASSISTANT, "Great to meet you. What would you like to know?"),
                new AiMessage(AiMessage.Role.USER, "I have two dogs in my house. How many paws are in my house?")),
                1000);

        assertThat(request).isEqualTo(fixture("request-multi-turn.json"));
        // No sampling or thinking knobs (research section 2).
        assertThat(request.path("generationConfig").has("temperature")).isFalse();
        assertThat(request.path("generationConfig").has("thinkingConfig")).isFalse();
    }

    @Test
    void readsTheReplyText() throws Exception {
        assertThat(mapper.fromResponse(fixture("success.json"))).isEqualTo("Two dogs have 8 paws.");
    }

    @Test
    void concatenatesParts() throws Exception {
        assertThat(mapper.fromResponse(fixture("multi-part.json"))).isEqualTo("Two dogs have 8 paws.");
    }

    @ParameterizedTest
    @ValueSource(strings = {"empty-candidates.json", "prompt-blocked.json", "response-blocked-safety.json",
            "empty-text.json"})
    void failuresAreProviderErrors(String name) throws Exception {
        JsonNode response = fixture(name);
        assertThatThrownBy(() -> mapper.fromResponse(response))
                .isInstanceOf(AiProviderErrorException.class)
                .hasMessage("AI_PROVIDER_ERROR");
    }

    @ParameterizedTest
    @ValueSource(strings = {"BLOCKLIST", "PROHIBITED_CONTENT", "SPII", "RECITATION", "OTHER", "SOMETHING_NEW"})
    void nonTextFinishReasonsFail(String reason) throws Exception {
        JsonNode response = objectMapper.readTree("{\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"x\"}]},"
                + "\"finishReason\":\"" + reason + "\"}]}");
        assertThatThrownBy(() -> mapper.fromResponse(response)).isInstanceOf(AiProviderErrorException.class);
    }

    @Test
    void maxTokensWithTextIsAnAnswer() throws Exception {
        JsonNode response = objectMapper.readTree("{\"candidates\":[{\"content\":{\"parts\":[{\"text\":\"partial\"}]},"
                + "\"finishReason\":\"MAX_TOKENS\"}]}");
        assertThat(mapper.fromResponse(response)).isEqualTo("partial");
    }

    @Test
    void retryDelayIsBestEffort() throws Exception {
        assertThat(mapper.retryDelay(fixture("error-429-retry-delay.json"))).contains(Duration.ofSeconds(17));
        assertThat(mapper.retryDelay(fixture("error-429.json"))).isEmpty();
        assertThat(mapper.retryDelay(null)).isEmpty();
    }
}

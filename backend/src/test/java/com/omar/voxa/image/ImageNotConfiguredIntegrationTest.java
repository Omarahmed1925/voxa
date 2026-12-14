package com.omar.voxa.image;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.support.TestConsent;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.TestPropertySource;

/**
 * Spec 007 AC4, bean wiring: the flag on with a blank GEMINI_IMAGE_MODEL (real {@code GeminiProvider}, no fake
 * profile). The app starts; /image answers 502 AI_PROVIDER_ERROR with the generic body and stores nothing.
 */
@TestPropertySource(properties = {
        "voxa.image-generation-enabled=true",
        "voxa.gemini.api-key=SENTINEL-KEY-77c1",
        "voxa.gemini.chat-model=test-model",
        "voxa.gemini.image-model=",
        "voxa.gemini.base-url=http://127.0.0.1:1"})
class ImageNotConfiguredIntegrationTest extends PostgresIntegrationTestBase {

    @LocalServerPort
    private int port;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private JdbcTemplate jdbc;

    private JsonNode post(String path, String json, String token, int expected) throws Exception {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                .POST(json == null ? HttpRequest.BodyPublishers.noBody() : HttpRequest.BodyPublishers.ofString(json));
        if (json != null) {
            request.header("Content-Type", "application/json");
        }
        if (token != null) {
            request.header("Authorization", "Bearer " + token);
        }
        HttpResponse<String> response = HttpClient.newHttpClient().send(request.build(),
                HttpResponse.BodyHandlers.ofString());
        assertThat(response.statusCode()).isEqualTo(expected);
        return objectMapper.readTree(response.body());
    }

    @Test
    void blankImageModelStartsAndAnswers502() throws Exception {
        String token = post("/api/v1/auth/register", "{\"email\":\"nc-" + UUID.randomUUID()
                + "@example.com\",\"password\":\"not-conf-pass-7\",\"displayName\":\"Nc\"}", null, 201)
                .get("accessToken").asText();
        TestConsent.grant(port, token);
        String id = post("/api/v1/conversations", null, token, 201).get("id").asText();

        JsonNode error = post("/api/v1/conversations/" + id + "/image", "{\"prompt\":\"a fox\"}", token, 502);

        assertThat(error.get("code").asText()).isEqualTo("AI_PROVIDER_ERROR");
        assertThat(error.get("message").asText()).isEqualTo("The assistant could not answer. Please try again.");
        assertThat(error.toString()).doesNotContain("Exception").doesNotContain("at com.");
        assertThat(jdbc.queryForObject("select count(*) from images where conversation_id = ?::uuid", Integer.class,
                id)).isZero();
    }
}

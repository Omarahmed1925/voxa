package com.omar.voxa.support;

import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;

/**
 * Spec 010 AC7: test fixtures grant the AI consent explicitly (over real HTTP, as the app does) before calling an AI
 * endpoint. {@code AiConsentGateIntegrationTest} covers the refusal without it.
 */
public final class TestConsent {

    public static final String BODY = "{\"version\":1}";
    private static final HttpClient HTTP = HttpClient.newHttpClient();

    private TestConsent() {
    }

    /** POST /api/v1/me/ai-consent for the token's user; fails the fixture unless it answers 200. */
    public static String grant(int port, String accessToken) {
        try {
            HttpResponse<String> response = HTTP.send(HttpRequest.newBuilder(
                            URI.create("http://localhost:" + port + "/api/v1/me/ai-consent"))
                    .header("Content-Type", "application/json")
                    .header("Authorization", "Bearer " + accessToken)
                    .POST(HttpRequest.BodyPublishers.ofString(BODY)).build(), HttpResponse.BodyHandlers.ofString());
            if (response.statusCode() != 200) {
                throw new IllegalStateException("AI consent failed: " + response.statusCode());
            }
            return accessToken;
        } catch (IOException e) {
            throw new IllegalStateException(e);
        } catch (InterruptedException e) {
            Thread.currentThread().interrupt();
            throw new IllegalStateException(e);
        }
    }
}

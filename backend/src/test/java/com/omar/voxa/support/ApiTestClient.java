package com.omar.voxa.support;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpHeaders;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.Map;
import java.util.UUID;

/** JSON calls over real HTTP for the stage 8 integration tests. */
public final class ApiTestClient {

    public record Reply(int status, JsonNode body, String raw, HttpHeaders headers) {

        public String code() {
            return body == null || !body.has("code") ? null : body.get("code").asText();
        }

        public String header(String name) {
            return headers.firstValue(name).orElse(null);
        }

        /** The body without its timestamp: two errors compare equal when only the time differs. */
        public String rawWithoutTimestamp() {
            return raw.replaceAll("\"timestamp\":\"[^\"]+\"", "");
        }
    }

    /** A registered user's tokens. */
    public record Account(String email, String password, String accessToken, String refreshToken, UUID id) {
    }

    private final HttpClient http = HttpClient.newBuilder().connectTimeout(Duration.ofSeconds(5)).build();
    private final int port;
    private final ObjectMapper objectMapper;

    public ApiTestClient(int port, ObjectMapper objectMapper) {
        this.port = port;
        this.objectMapper = objectMapper;
    }

    public Reply send(String method, String path, String json, String token) throws IOException, InterruptedException {
        return send(method, path, json, token, Map.of());
    }

    public Reply send(String method, String path, String json, String token, Map<String, String> headers)
            throws IOException, InterruptedException {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                .timeout(Duration.ofSeconds(30))
                .method(method, json == null ? HttpRequest.BodyPublishers.noBody()
                        : HttpRequest.BodyPublishers.ofString(json));
        if (json != null) {
            request.header("Content-Type", "application/json");
        }
        if (token != null) {
            request.header("Authorization", "Bearer " + token);
        }
        headers.forEach(request::header);
        HttpResponse<String> response = http.send(request.build(), HttpResponse.BodyHandlers.ofString());
        String raw = response.body();
        JsonNode body = null;
        if (raw != null && !raw.isEmpty() && response.headers().firstValue("Content-Type").orElse("")
                .startsWith("application/json")) {
            body = objectMapper.readTree(raw);
        }
        return new Reply(response.statusCode(), body, raw == null ? "" : raw, response.headers());
    }

    public Account register(String name, String password) throws IOException, InterruptedException {
        return register(name + "-" + UUID.randomUUID() + "@example.com", name, password);
    }

    public Account register(String email, String name, String password) throws IOException, InterruptedException {
        Account account = registerWithoutConsent(email, name, password);
        TestConsent.grant(port, account.accessToken());
        return account;
    }

    /** Registration only: no AI consent and no other authenticated call (nothing cached for the user yet). */
    public Account registerWithoutConsent(String email, String name, String password)
            throws IOException, InterruptedException {
        Reply reply = send("POST", "/api/v1/auth/register", "{\"email\":\"" + email + "\",\"password\":\"" + password
                + "\",\"displayName\":\"" + name + "\"}", null);
        if (reply.status() != 201) {
            throw new IllegalStateException("register failed: " + reply.status() + " " + reply.code());
        }
        return account(email, password, reply.body());
    }

    public Reply login(String email, String password) throws IOException, InterruptedException {
        return send("POST", "/api/v1/auth/login", "{\"email\":\"" + email + "\",\"password\":\"" + password + "\"}",
                null);
    }

    public Account account(String email, String password, JsonNode authBody) {
        return new Account(email, password, authBody.get("accessToken").asText(),
                authBody.get("refreshToken").asText(), UUID.fromString(authBody.at("/user/id").asText()));
    }

    public String conversation(String token) throws IOException, InterruptedException {
        return send("POST", "/api/v1/conversations", null, token).body().get("id").asText();
    }

    public static String content(String text, UUID clientMessageId) {
        return "{\"content\":\"" + text + "\"" + (clientMessageId == null ? ""
                : ",\"clientMessageId\":\"" + clientMessageId + "\"") + "}";
    }

    public static String prompt(String text, UUID clientMessageId) {
        return "{\"prompt\":\"" + text + "\"" + (clientMessageId == null ? ""
                : ",\"clientMessageId\":\"" + clientMessageId + "\"") + "}";
    }
}

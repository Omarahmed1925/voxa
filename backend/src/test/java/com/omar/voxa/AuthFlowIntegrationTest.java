package com.omar.voxa;

import static org.assertj.core.api.Assertions.assertThat;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.util.ArrayList;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * AC3c: the full register → login → /me → refresh → reuse → logout flow over real HTTP against Postgres,
 * including that the reuse revocation is committed although the request fails.
 */
@ExtendWith(OutputCaptureExtension.class)
class AuthFlowIntegrationTest extends PostgresIntegrationTestBase {

    private static final String PASSWORD = "flow-test-pass-9";

    @LocalServerPort
    private int port;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private ObjectMapper objectMapper;

    private final HttpClient http = HttpClient.newHttpClient();

    private record Reply(int status, JsonNode body, String wwwAuthenticate) {
    }

    private Reply send(String method, String path, String json, String accessToken)
            throws IOException, InterruptedException {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                .method(method, json == null ? HttpRequest.BodyPublishers.noBody()
                        : HttpRequest.BodyPublishers.ofString(json))
                .header("Content-Type", "application/json");
        if (accessToken != null) {
            request.header("Authorization", "Bearer " + accessToken);
        }
        HttpResponse<String> response = http.send(request.build(), HttpResponse.BodyHandlers.ofString());
        JsonNode body = response.body().isEmpty() ? null : objectMapper.readTree(response.body());
        return new Reply(response.statusCode(), body,
                response.headers().firstValue("WWW-Authenticate").orElse(null));
    }

    private Reply post(String path, String json) throws IOException, InterruptedException {
        return send("POST", path, json, null);
    }

    private static String refreshBody(String token) {
        return "{\"refreshToken\":\"" + token + "\"}";
    }

    private int activeTokens(UUID userId) {
        return jdbc.queryForObject("select count(*) from refresh_tokens where user_id = ? and revoked = false",
                Integer.class, userId);
    }

    private int allTokens(UUID userId) {
        return jdbc.queryForObject("select count(*) from refresh_tokens where user_id = ?", Integer.class, userId);
    }

    @Test
    void fullAuthFlowWithRotationReuseDetectionAndLogout(CapturedOutput output) throws Exception {
        String local = "flow-" + UUID.randomUUID();
        List<String> rawRefreshTokens = new ArrayList<>();

        // register (201), email normalized
        Reply registered = post("/api/v1/auth/register", "{\"email\":\" " + local + "@Example.COM \",\"password\":\""
                + PASSWORD + "\",\"displayName\":\" Flow User \"}");
        assertThat(registered.status()).isEqualTo(201);
        assertThat(registered.body().at("/user/email").asText()).isEqualTo(local + "@example.com");
        assertThat(registered.body().at("/user/displayName").asText()).isEqualTo("Flow User");
        UUID userId = UUID.fromString(registered.body().at("/user/id").asText());
        rawRefreshTokens.add(registered.body().get("refreshToken").asText());
        assertThat(jdbc.queryForObject("select password_hash from users where id = ?", String.class, userId))
                .startsWith("$2").doesNotContain(PASSWORD);

        // same email, different case -> 409
        Reply duplicate = post("/api/v1/auth/register", "{\"email\":\"" + local.toUpperCase() + "@example.com\","
                + "\"password\":\"" + PASSWORD + "\",\"displayName\":\"Other\"}");
        assertThat(duplicate.status()).isEqualTo(409);
        assertThat(duplicate.body().get("code").asText()).isEqualTo("EMAIL_TAKEN");

        // login with upper-case email (200)
        Reply login = post("/api/v1/auth/login",
                "{\"email\":\"" + local.toUpperCase() + "@EXAMPLE.com\",\"password\":\"" + PASSWORD + "\"}");
        assertThat(login.status()).isEqualTo(200);
        String access = login.body().get("accessToken").asText();
        String r1 = login.body().get("refreshToken").asText();
        rawRefreshTokens.add(r1);

        // wrong password and unknown email answer identically
        Reply wrongPassword = post("/api/v1/auth/login",
                "{\"email\":\"" + local + "@example.com\",\"password\":\"wrong-pass-1\"}");
        Reply unknownEmail = post("/api/v1/auth/login",
                "{\"email\":\"nobody-" + UUID.randomUUID() + "@example.com\",\"password\":\"wrong-pass-1\"}");
        assertThat(wrongPassword.status()).isEqualTo(401).isEqualTo(unknownEmail.status());
        assertThat(wrongPassword.body().get("code")).isEqualTo(unknownEmail.body().get("code"));
        assertThat(wrongPassword.body().get("message")).isEqualTo(unknownEmail.body().get("message"));

        // /me (200) with the access token; 401 without
        Reply me = send("GET", "/api/v1/me", null, access);
        assertThat(me.status()).isEqualTo(200);
        assertThat(me.body().get("id").asText()).isEqualTo(userId.toString());
        assertThat(me.body().get("displayName").asText()).isEqualTo("Flow User");
        Reply anonymousMe = send("GET", "/api/v1/me", null, null);
        assertThat(anonymousMe.status()).isEqualTo(401);
        assertThat(anonymousMe.body().get("code").asText()).isEqualTo("UNAUTHORIZED");
        assertThat(anonymousMe.wwwAuthenticate()).isEqualTo("Bearer realm=\"voxa\"");

        // refresh R1 -> R2 (rotation)
        Reply rotated = post("/api/v1/auth/refresh", refreshBody(r1));
        assertThat(rotated.status()).isEqualTo(200);
        String r2 = rotated.body().get("refreshToken").asText();
        rawRefreshTokens.add(r2);
        assertThat(r2).isNotEqualTo(r1);
        assertThat(send("GET", "/api/v1/me", null, rotated.body().get("accessToken").asText()).status())
                .isEqualTo(200);
        assertThat(activeTokens(userId)).isEqualTo(2); // register token + R2

        // replay R1 -> reuse: 401 TOKEN_INVALID and EVERY token of the user revoked (committed)
        Reply reuse = post("/api/v1/auth/refresh", refreshBody(r1));
        assertThat(reuse.status()).isEqualTo(401);
        assertThat(reuse.body().get("code").asText()).isEqualTo("TOKEN_INVALID");
        assertThat(reuse.wwwAuthenticate()).contains("error=\"invalid_token\"");
        assertThat(activeTokens(userId)).isZero();
        assertThat(allTokens(userId)).isEqualTo(3);
        assertThat(output.getAll()).contains("Refresh token reuse detected for user " + userId);

        // the legitimate holder's newest token is dead too
        Reply afterReuse = post("/api/v1/auth/refresh", refreshBody(r2));
        assertThat(afterReuse.status()).isEqualTo(401);
        assertThat(afterReuse.body().get("code").asText()).isEqualTo("TOKEN_INVALID");

        // log in again -> R3; logout twice (idempotent); R3 can no longer refresh
        Reply relogin = post("/api/v1/auth/login",
                "{\"email\":\"" + local + "@example.com\",\"password\":\"" + PASSWORD + "\"}");
        assertThat(relogin.status()).isEqualTo(200);
        String r3 = relogin.body().get("refreshToken").asText();
        rawRefreshTokens.add(r3);
        assertThat(post("/api/v1/auth/logout", refreshBody(r3)).status()).isEqualTo(204);
        assertThat(activeTokens(userId)).isZero();
        assertThat(post("/api/v1/auth/logout", refreshBody(r3)).status()).isEqualTo(204);
        assertThat(post("/api/v1/auth/logout", refreshBody("never-issued")).status()).isEqualTo(204);
        Reply afterLogout = post("/api/v1/auth/refresh", refreshBody(r3));
        assertThat(afterLogout.status()).isEqualTo(401);
        assertThat(afterLogout.body().get("code").asText()).isEqualTo("TOKEN_INVALID");

        // only hashes are stored
        List<String> hashes = jdbc.queryForList("select token_hash from refresh_tokens where user_id = ?",
                String.class, userId);
        assertThat(hashes).hasSize(4).allMatch(hash -> hash.matches("[0-9a-f]{64}"));
        assertThat(hashes).doesNotContainAnyElementsOf(rawRefreshTokens);

        // nothing secret in the log
        assertThat(output.getAll()).doesNotContain(PASSWORD).doesNotContain(access).doesNotContain("eyJ");
        rawRefreshTokens.forEach(raw -> assertThat(output.getAll()).doesNotContain(raw));
    }

    @Test
    void apiDocsArePublicAndDeclareBearerAuth() throws Exception {
        HttpResponse<String> docs = http.send(HttpRequest.newBuilder(
                URI.create("http://localhost:" + port + "/v3/api-docs")).build(), HttpResponse.BodyHandlers.ofString());

        assertThat(docs.statusCode()).isEqualTo(200);
        JsonNode scheme = objectMapper.readTree(docs.body()).at("/components/securitySchemes/bearerAuth");
        assertThat(scheme.get("type").asText()).isEqualTo("http");
        assertThat(scheme.get("scheme").asText()).isEqualTo("bearer");
        assertThat(scheme.get("bearerFormat").asText()).isEqualTo("JWT");
        JsonNode meSecurity = objectMapper.readTree(docs.body()).at("/paths/~1api~1v1~1me/get/security");
        assertThat(meSecurity.toString()).contains("bearerAuth");
        JsonNode loginSecurity = objectMapper.readTree(docs.body()).at("/paths/~1api~1v1~1auth~1login/post/security");
        assertThat(loginSecurity.isMissingNode()).isTrue();
    }

    @Test
    void healthStaysPublicAndAnonymousUnknownPathsAre401() throws Exception {
        assertThat(send("GET", "/api/v1/health", null, null).status()).isEqualTo(200);
        Reply unknown = send("GET", "/api/v1/nope", null, null);
        assertThat(unknown.status()).isEqualTo(401);
        assertThat(unknown.body().get("code").asText()).isEqualTo("UNAUTHORIZED");
    }
}

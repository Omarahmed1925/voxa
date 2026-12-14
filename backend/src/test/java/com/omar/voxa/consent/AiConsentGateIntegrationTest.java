package com.omar.voxa.consent;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.reset;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.support.ApiTestClient;
import com.omar.voxa.support.ApiTestClient.Reply;
import com.omar.voxa.support.TestConsent;
import java.sql.Timestamp;
import java.util.List;
import java.util.Map;
import java.util.Set;
import java.util.TreeSet;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.beans.factory.annotation.Qualifier;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.web.bind.annotation.RequestMethod;
import org.springframework.web.method.HandlerMethod;
import org.springframework.web.servlet.mvc.method.RequestMappingInfo;
import org.springframework.web.servlet.mvc.method.annotation.RequestMappingHandlerMapping;

/**
 * Spec 010 AC6-AC7 over real HTTP against Postgres: without consent every AI route answers 403 AI_CONSENT_REQUIRED and
 * the (stub) provider is never called and nothing is stored; {@code POST /me/ai-consent} records it idempotently and
 * {@code GET /me} shows it; the set of gated routes is pinned.
 */
@TestPropertySource(properties = "voxa.image-generation-enabled=true")
class AiConsentGateIntegrationTest extends PostgresIntegrationTestBase {

    private static final String PASSWORD = "consent-gate-pass-7";

    @LocalServerPort
    private int port;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    @Qualifier("requestMappingHandlerMapping")
    private RequestMappingHandlerMapping mappings;

    @MockitoBean
    private AiProvider aiProvider;

    private ApiTestClient api;

    @BeforeEach
    void setUp() {
        api = new ApiTestClient(port, objectMapper);
        reset(aiProvider);
        when(aiProvider.chat(anyString(), any())).thenReturn("An answer");
        when(aiProvider.classifyIntent(anyString(), anyString())).thenReturn("TEXT");
    }

    /** A user registered without the fixture's consent grant (ApiTestClient.register grants it). */
    private ApiTestClient.Account registerWithoutConsent() throws Exception {
        String email = "noconsent-" + UUID.randomUUID() + "@example.com";
        Reply reply = api.send("POST", "/api/v1/auth/register", "{\"email\":\"" + email + "\",\"password\":\""
                + PASSWORD + "\",\"displayName\":\"Nc\"}", null);
        assertThat(reply.status()).isEqualTo(201);
        assertThat(reply.body().at("/user/aiConsent").asBoolean()).isFalse();
        return api.account(email, PASSWORD, reply.body());
    }

    @Test
    void everyAiRouteIsRefusedWithoutConsentAndNoAiCallIsMade() throws Exception {
        ApiTestClient.Account user = registerWithoutConsent();
        String token = user.accessToken();
        String conversation = api.conversation(token);
        assertThat(api.send("GET", "/api/v1/me", null, token).body().get("aiConsent").asBoolean()).isFalse();

        String base = "/api/v1/conversations/" + conversation;
        List<String[]> calls = List.of(
                new String[] {base + "/chat", ApiTestClient.content("hi", null)},
                new String[] {base + "/chat/stream", ApiTestClient.content("hi", null)},
                new String[] {base + "/assist", ApiTestClient.content("hi", null)},
                new String[] {base + "/assist/stream", ApiTestClient.content("hi", null)},
                new String[] {base + "/image", ApiTestClient.prompt("a fox", null)},
                // Checked first: even an invalid body or an unknown conversation is the consent answer.
                new String[] {base + "/chat", "{\"content\":\"\"}"},
                new String[] {"/api/v1/conversations/" + UUID.randomUUID() + "/chat", ApiTestClient.content("hi", null)});
        for (String[] call : calls) {
            boolean stream = call[0].endsWith("/stream");
            Reply reply = api.send("POST", call[0], call[1], token,
                    stream ? Map.of("Accept", "text/event-stream") : Map.of());
            assertThat(reply.status()).as(call[0]).isEqualTo(403);
            assertThat(reply.code()).as(call[0]).isEqualTo("AI_CONSENT_REQUIRED");
        }
        verifyNoInteractions(aiProvider);
        assertThat(jdbc.queryForObject("select count(*) from messages where conversation_id = ?::uuid", Integer.class,
                conversation)).isZero();
        assertThat(jdbc.queryForObject("select count(*) from usage_counters where user_id = ?", Integer.class,
                user.id())).isZero();

        // Agree: then the same chat works.
        Reply agreed = api.send("POST", "/api/v1/me/ai-consent", TestConsent.BODY, token);
        assertThat(agreed.status()).isEqualTo(200);
        assertThat(agreed.body().get("aiConsent").asBoolean()).isTrue();
        assertThat(api.send("POST", base + "/chat", ApiTestClient.content("hi", null), token).status()).isEqualTo(201);
        verify(aiProvider).chat(anyString(), any());
    }

    @Test
    void consentIsRecordedIdempotentlyAndValidated() throws Exception {
        ApiTestClient.Account user = registerWithoutConsent();
        String token = user.accessToken();

        for (String bad : List.of("{}", "{\"version\":2}", "{\"version\":0}", "{\"version\":\"x\"}", "{")) {
            Reply invalid = api.send("POST", "/api/v1/me/ai-consent", bad, token);
            assertThat(invalid.status()).as(bad).isEqualTo(400);
            assertThat(invalid.code()).isEqualTo("VALIDATION_ERROR");
        }
        assertThat(api.send("POST", "/api/v1/me/ai-consent", TestConsent.BODY, null).status()).isEqualTo(401);
        assertThat(jdbc.queryForObject("select ai_consent_at from users where id = ?", Timestamp.class, user.id()))
                .isNull();

        assertThat(api.send("POST", "/api/v1/me/ai-consent", TestConsent.BODY, token).status()).isEqualTo(200);
        Timestamp first = jdbc.queryForObject("select ai_consent_at from users where id = ?", Timestamp.class,
                user.id());
        assertThat(first).isNotNull();
        Thread.sleep(5);
        Reply again = api.send("POST", "/api/v1/me/ai-consent", TestConsent.BODY, token);
        assertThat(again.status()).isEqualTo(200);
        assertThat(again.body().get("aiConsent").asBoolean()).isTrue();
        assertThat(jdbc.queryForObject("select ai_consent_at from users where id = ?", Timestamp.class, user.id()))
                .isEqualTo(first);
        assertThat(jdbc.queryForObject("select ai_consent_version from users where id = ?", Integer.class, user.id()))
                .isEqualTo(1);
        JsonNode me = api.send("GET", "/api/v1/me", null, token).body();
        assertThat(me.get("aiConsent").asBoolean()).isTrue();
        // A fresh login carries it too.
        assertThat(api.login(user.email(), PASSWORD).body().at("/user/aiConsent").asBoolean()).isTrue();
    }

    /** The gate covers exactly the routes that call the AI provider (a new AI route must be added here). */
    @Test
    void theGatedRoutesArePinned() {
        Set<String> gated = new TreeSet<>();
        for (Map.Entry<RequestMappingInfo, HandlerMethod> entry : mappings.getHandlerMethods().entrySet()) {
            if (entry.getValue().hasMethodAnnotation(RequiresAiConsent.class)) {
                for (String pattern : entry.getKey().getPatternValues()) {
                    for (RequestMethod method : entry.getKey().getMethodsCondition().getMethods()) {
                        gated.add(method.name() + " " + pattern);
                    }
                }
            }
        }
        assertThat(gated).containsExactly(
                "POST /api/v1/conversations/{id}/assist",
                "POST /api/v1/conversations/{id}/assist/stream",
                "POST /api/v1/conversations/{id}/chat",
                "POST /api/v1/conversations/{id}/chat/stream",
                "POST /api/v1/conversations/{id}/image");
    }
}

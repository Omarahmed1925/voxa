package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.clearInvocations;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.mockingDetails;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.asyncDispatch;
import static org.springframework.test.web.servlet.request.MockMvcRequestBuilders.post;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.request;
import static org.springframework.test.web.servlet.result.MockMvcResultMatchers.status;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.ai.AiMessage;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.AiProviderBusyException;
import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.support.SseTestClient;
import com.omar.voxa.support.TestConsent;
import java.io.IOException;
import java.net.URI;
import java.net.http.HttpClient;
import java.net.http.HttpRequest;
import java.net.http.HttpResponse;
import java.time.Duration;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.concurrent.atomic.AtomicReference;
import java.util.function.Consumer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.autoconfigure.web.servlet.AutoConfigureMockMvc;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.http.HttpHeaders;
import org.springframework.http.MediaType;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.web.servlet.MockMvc;
import org.springframework.test.web.servlet.MvcResult;

/**
 * {@code POST .../chat/stream} over real HTTP (Tomcat) against Postgres, with a scripted {@link AiProvider} (never
 * Gemini). The whole class runs with a <b>Hikari pool of one connection</b> (2 s acquisition timeout): any path that
 * held a connection while streaming would starve the next statement (spec 006 AC7). Deadline 2 s, heartbeat 0.2 s and
 * two stream threads keep the timing tests short.
 */
@AutoConfigureMockMvc
@TestPropertySource(properties = {
        "spring.datasource.hikari.maximum-pool-size=1",
        "spring.datasource.hikari.minimum-idle=1",
        "spring.datasource.hikari.connection-timeout=2000",
        "voxa.chat.stream.deadline=PT2S",
        "voxa.chat.stream.heartbeat=PT0.2S",
        "voxa.chat.stream.max-concurrent=2",
        // The global pool (2) is tested here; the per-user cap (spec 008) has its own test in UsageLimitsIntegrationTest.
        "voxa.chat.max-concurrent-streams-per-user=5"})
class ChatStreamIntegrationTest extends PostgresIntegrationTestBase {

    private static final String PASSWORD = "stream-flow-pass-7";

    @LocalServerPort
    private int port;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private MockMvc mockMvc;

    @Autowired
    private ChatStreamWorkers workers;

    @MockitoBean
    private AiProvider aiProvider;

    private final HttpClient http = HttpClient.newHttpClient();
    private SseTestClient sse;
    private final CountDownLatch release = new CountDownLatch(1);

    @BeforeEach
    void setUp() {
        sse = new SseTestClient(port);
    }

    @AfterEach
    void releaseBlockedStreams() {
        release.countDown();
        await().atMost(Duration.ofSeconds(5)).until(() -> workers.active() == 0);
    }

    // ---- helpers ----

    private record Reply(int status, JsonNode body, HttpResponse<String> raw) {
    }

    private Reply send(String method, String path, String json, String token) throws IOException, InterruptedException {
        HttpRequest.Builder request = HttpRequest.newBuilder(URI.create("http://localhost:" + port + path))
                .method(method, json == null ? HttpRequest.BodyPublishers.noBody()
                        : HttpRequest.BodyPublishers.ofString(json));
        if (json != null) {
            request.header("Content-Type", "application/json");
        }
        if (token != null) {
            request.header("Authorization", "Bearer " + token);
        }
        HttpResponse<String> response = http.send(request.build(), HttpResponse.BodyHandlers.ofString());
        return new Reply(response.statusCode(),
                response.body().isEmpty() ? null : objectMapper.readTree(response.body()), response);
    }

    private String register(String name) throws IOException, InterruptedException {
        String email = name + "-" + UUID.randomUUID() + "@example.com";
        return TestConsent.grant(port, send("POST", "/api/v1/auth/register", "{\"email\":\"" + email
                + "\",\"password\":\"" + PASSWORD + "\",\"displayName\":\"" + name + "\"}", null).body()
                .get("accessToken").asText());
    }

    private String conversation(String token) throws IOException, InterruptedException {
        return send("POST", "/api/v1/conversations", null, token).body().get("id").asText();
    }

    private static String streamPath(String id) {
        return "/api/v1/conversations/" + id + "/chat/stream";
    }

    private static String body(String content, UUID clientMessageId) {
        return "{\"content\":\"" + content + "\"" + (clientMessageId == null ? ""
                : ",\"clientMessageId\":\"" + clientMessageId + "\"") + "}";
    }

    private int count(String conversationId) {
        return jdbc.queryForObject("select count(*) from messages where conversation_id = ?::uuid", Integer.class,
                conversationId);
    }

    private JsonNode json(SseTestClient.Event event) throws IOException {
        return objectMapper.readTree(event.data());
    }

    private interface Script {
        String run(Consumer<String> onDelta) throws Exception;
    }

    private void script(Script script) {
        doAnswer(invocation -> {
            Consumer<String> onDelta = invocation.getArgument(2);
            return script.run(onDelta);
        }).when(aiProvider).stream(anyString(), any(), any());
    }

    private void streams(String... chunks) {
        script(onDelta -> {
            for (String chunk : chunks) {
                onDelta.accept(chunk);
            }
            return String.join("", chunks).strip();
        });
    }

    private int streamCalls() {
        return (int) mockingDetails(aiProvider).getInvocations().stream()
                .filter(i -> i.getMethod().getName().equals("stream")).count();
    }

    // ---- tests ----

    @Test
    void completeStreamSendsDeltasThenDoneAndStoresBothMessages() throws Exception {
        String token = register("ann");
        String id = conversation(token);
        streams("Hel", "lo", " world");

        SseTestClient.Reply reply = sse.post(streamPath(id), body("  Hi there \\n", null), token);

        assertThat(reply.status()).isEqualTo(200);
        assertThat(reply.headers().firstValue("Content-Type").orElse("")).startsWith("text/event-stream");
        assertThat(reply.headers().firstValue("Cache-Control").orElse("")).contains("no-store");
        assertThat(reply.headers().firstValue("X-Accel-Buffering")).hasValue("no");
        // Accept-Encoding: gzip was sent; SSE is never compressed.
        assertThat(reply.headers().firstValue("Content-Encoding")).isEmpty();
        assertThat(reply.names()).containsExactly("delta", "delta", "delta", "done");
        assertThat(reply.events().subList(0, 3)).extracting(e -> objectMapper.readTree(e.data()).get("text").asText())
                .containsExactly("Hel", "lo", " world");
        JsonNode done = json(reply.last());
        assertThat(done.at("/userMessage/content").asText()).isEqualTo("Hi there");
        assertThat(done.at("/userMessage/role").asText()).isEqualTo("USER");
        assertThat(done.at("/assistantMessage/content").asText()).isEqualTo("Hello world");
        assertThat(done.at("/assistantMessage/id").asText()).isNotBlank();
        assertThat(done.at("/conversation/title").asText()).isEqualTo("Hi there");
        assertThat(count(id)).isEqualTo(2);
        // The same context window as /chat: the new user message last.
        List<AiMessage> history = mockingDetails(aiProvider).getInvocations().iterator().next().getArgument(1);
        assertThat(history).extracting(AiMessage::text).containsExactly("Hi there");
    }

    @Test
    void asyncDispatchAtStreamEndIsAuthorizedAndForeignIdsAre404BeforeStreaming() throws Exception {
        String token = register("mvc");
        String other = register("eve");
        String id = conversation(token);
        streams("One", " two");

        // The ASYNC dispatch at the end of the stream runs the security chain again (research 006 section 2).
        MvcResult started = mockMvc.perform(post(streamPath(id)).header(HttpHeaders.AUTHORIZATION, "Bearer " + token)
                        .contentType(MediaType.APPLICATION_JSON).accept(MediaType.TEXT_EVENT_STREAM)
                        .content(body("mvc", null)))
                .andExpect(request().asyncStarted()).andReturn();
        await().atMost(Duration.ofSeconds(5)).until(() -> started.getResponse().getContentAsString()
                .contains("event:done"));
        MvcResult finished = mockMvc.perform(asyncDispatch(started)).andExpect(status().isOk()).andReturn();
        assertThat(finished.getResponse().getContentAsString()).contains("event:delta").contains("event:done")
                .doesNotContain("UNAUTHORIZED");
        assertThat(count(id)).isEqualTo(2);

        // Foreign and unknown ids: the identical 404, as JSON, before anything streams; the AI is never called.
        clearInvocations(aiProvider);
        int rows = count(id);
        SseTestClient.Reply foreign = sse.post(streamPath(id), body("x", null), other);
        SseTestClient.Reply unknown = sse.post(streamPath(UUID.randomUUID().toString()), body("x", null), other);
        for (SseTestClient.Reply r : List.of(foreign, unknown)) {
            assertThat(r.status()).isEqualTo(404);
            assertThat(r.headers().firstValue("Content-Type").orElse("")).startsWith("application/json");
            assertThat(objectMapper.readTree(r.raw()).get("code").asText()).isEqualTo("CONVERSATION_NOT_FOUND");
        }
        assertThat(foreign.raw().replaceAll("\"timestamp\":\"[^\"]+\"", ""))
                .isEqualTo(unknown.raw().replaceAll("\"timestamp\":\"[^\"]+\"", ""));
        assertThat(streamCalls()).isZero();
        assertThat(count(id)).isEqualTo(rows);
    }

    @Test
    void validationAndAuthFailuresAreJsonErrorsBeforeStreaming() throws Exception {
        String token = register("val");
        String id = conversation(token);

        for (String bad : List.of("{\"content\":\"   \"}", "{\"content\":\"a\\u0007b\"}",
                "{\"content\":\"" + "x".repeat(4001) + "\"}", "{\"content\":\"ok\",\"clientMessageId\":\"nope\"}")) {
            SseTestClient.Reply reply = sse.post(streamPath(id), bad, token);
            assertThat(reply.status()).isEqualTo(400);
            assertThat(reply.headers().firstValue("Content-Type").orElse("")).startsWith("application/json");
            assertThat(objectMapper.readTree(reply.raw()).get("code").asText()).isEqualTo("VALIDATION_ERROR");
        }
        SseTestClient.Reply noToken = sse.post(streamPath(id), body("hi", null), null);
        assertThat(noToken.status()).isEqualTo(401);
        assertThat(objectMapper.readTree(noToken.raw()).get("code").asText()).isEqualTo("UNAUTHORIZED");
        assertThat(streamCalls()).isZero();
    }

    @Test
    void providerFailureBeforeAnyDeltaSendsErrorAndStoresNothing() throws Exception {
        String token = register("busy");
        String id = conversation(token);

        script(onDelta -> {
            throw new AiProviderBusyException(Duration.ofSeconds(12));
        });
        SseTestClient.Reply busy = sse.post(streamPath(id), body("hello", null), token);
        assertThat(busy.status()).isEqualTo(200);
        assertThat(busy.names()).containsExactly("error");
        JsonNode error = json(busy.last());
        assertThat(error.get("code").asText()).isEqualTo("AI_PROVIDER_BUSY");
        assertThat(error.get("message").asText()).isEqualTo("The AI is busy, try again in a moment.");
        assertThat(error.get("retryAfterSeconds").asLong()).isEqualTo(12);

        script(onDelta -> {
            throw new AiProviderErrorException("http_400");
        });
        SseTestClient.Reply failed = sse.post(streamPath(id), body("hello", null), token);
        JsonNode providerError = json(failed.last());
        assertThat(failed.names()).containsExactly("error");
        assertThat(providerError.get("code").asText()).isEqualTo("AI_PROVIDER_ERROR");
        assertThat(providerError.get("message").asText()).isEqualTo("The assistant could not answer. Please try again.");
        assertThat(providerError.has("retryAfterSeconds")).isFalse();
        assertThat(failed.raw()).doesNotContain("http_400");

        // A provider breaking the contract with a blank reply: error, nothing stored.
        script(onDelta -> "  ");
        assertThat(json(sse.post(streamPath(id), body("hello", null), token).last()).get("code").asText())
                .isEqualTo("AI_PROVIDER_ERROR");
        assertThat(count(id)).isZero();
    }

    @Test
    void midStreamFailureStoresNothingAndARetryWithTheSameIdRunsAFreshTurn() throws Exception {
        String token = register("mid");
        String id = conversation(token);
        UUID clientId = UUID.randomUUID();
        script(onDelta -> {
            onDelta.accept("Partial ");
            onDelta.accept("text");
            throw new AiProviderErrorException("finish_safety");
        });

        SseTestClient.Reply broken = sse.post(streamPath(id), body("tell me", clientId), token);
        assertThat(broken.names()).containsExactly("delta", "delta", "error");
        assertThat(json(broken.last()).get("code").asText()).isEqualTo("AI_PROVIDER_ERROR");
        assertThat(count(id)).isZero();

        streams("Fresh", " answer");
        SseTestClient.Reply retried = sse.post(streamPath(id), body("tell me", clientId), token);
        assertThat(retried.names()).containsExactly("delta", "delta", "done");
        assertThat(json(retried.last()).at("/assistantMessage/content").asText()).isEqualTo("Fresh answer");
        assertThat(streamCalls()).isEqualTo(2);
        assertThat(count(id)).isEqualTo(2);
    }

    @Test
    void completedClientMessageIdIsReplayedWithoutCallingTheProviderOnBothEndpoints() throws Exception {
        String token = register("idem");
        String id = conversation(token);
        UUID clientId = UUID.randomUUID();
        streams("Stored", " reply");

        JsonNode first = json(sse.post(streamPath(id), body("same", clientId), token).last());
        SseTestClient.Reply again = sse.post(streamPath(id), body("same", clientId), token);
        assertThat(again.names()).containsExactly("done");
        JsonNode replayed = json(again.last());
        assertThat(replayed.at("/userMessage/id")).isEqualTo(first.at("/userMessage/id"));
        assertThat(replayed.at("/assistantMessage/id")).isEqualTo(first.at("/assistantMessage/id"));
        assertThat(replayed.at("/assistantMessage/content").asText()).isEqualTo("Stored reply");

        Reply chatReplay = send("POST", "/api/v1/conversations/" + id + "/chat", body("same", clientId), token);
        assertThat(chatReplay.status()).isEqualTo(201);
        assertThat(chatReplay.body().at("/assistantMessage/id")).isEqualTo(first.at("/assistantMessage/id"));
        assertThat(streamCalls()).isEqualTo(1);
        assertThat(count(id)).isEqualTo(2);

        // /chat honours it too; a new id is a new turn.
        doAnswer(invocation -> "chat reply").when(aiProvider).chat(anyString(), any());
        UUID other = UUID.randomUUID();
        JsonNode viaChat = send("POST", "/api/v1/conversations/" + id + "/chat", body("next", other), token).body();
        JsonNode viaChatAgain = send("POST", "/api/v1/conversations/" + id + "/chat", body("next", other), token)
                .body();
        assertThat(viaChatAgain.at("/userMessage/id")).isEqualTo(viaChat.at("/userMessage/id"));
        assertThat(count(id)).isEqualTo(4);
        assertThat(jdbc.queryForObject("select count(*) from messages where conversation_id = ?::uuid "
                + "and client_message_id is not null", Integer.class, id)).isEqualTo(2);
    }

    @Test
    void clientDisconnectCancelsTheProviderPromptlyAndStoresNothing() throws Exception {
        String token = register("gone");
        String id = conversation(token);
        AtomicInteger sent = new AtomicInteger();
        AtomicReference<String> ending = new AtomicReference<>();
        CountDownLatch ended = new CountDownLatch(1);
        script(onDelta -> {
            try {
                for (int i = 0; i < 400; i++) {
                    onDelta.accept("word" + i + " ");
                    sent.incrementAndGet();
                    Thread.sleep(25);
                }
                ending.set("completed");
                return "all words";
            } catch (InterruptedException ex) {
                ending.set("interrupted");
                throw new AiProviderErrorException("cancelled");
            } catch (RuntimeException ex) {
                ending.set("stopped by the stream");
                throw ex;
            } finally {
                ended.countDown();
            }
        });

        String read = sse.postAndDisconnectAfter(streamPath(id), body("long one", null), token, "word2 ");
        assertThat(read).contains("event:delta");

        assertThat(ended.await(5, TimeUnit.SECONDS)).isTrue();
        assertThat(ending.get()).isNotEqualTo("completed");
        assertThat(sent.get()).isLessThan(400);
        assertThat(count(id)).isZero();
    }

    @Test
    void stalledStreamHitsTheDeadlineSendsErrorAndCancelsTheProvider() throws Exception {
        String token = register("stall");
        String id = conversation(token);
        CountDownLatch interrupted = new CountDownLatch(1);
        script(onDelta -> {
            onDelta.accept("Thinking ");
            try {
                Thread.sleep(30_000);
            } catch (InterruptedException ex) {
                interrupted.countDown();
                throw new AiProviderErrorException("cancelled");
            }
            return "never";
        });

        long started = System.nanoTime();
        SseTestClient.Reply reply = sse.post(streamPath(id), body("stall", null), token);
        long tookMs = (System.nanoTime() - started) / 1_000_000;

        assertThat(reply.names()).containsExactly("delta", "error");
        assertThat(json(reply.last()).get("code").asText()).isEqualTo("AI_PROVIDER_ERROR");
        assertThat(tookMs).isBetween(1_500L, 6_000L);
        assertThat(interrupted.await(2, TimeUnit.SECONDS)).isTrue();
        // Heartbeat comments kept the silent stream alive.
        assertThat(reply.comments()).contains("keepalive");
        assertThat(count(id)).isZero();
    }

    @Test
    void noConnectionIsHeldWhileStreamingAndADeleteDuringTheStreamStoresNothing() throws Exception {
        String token = register("pool");
        String id = conversation(token);
        CountDownLatch streaming = new CountDownLatch(1);
        script(onDelta -> {
            onDelta.accept("Slow ");
            streaming.countDown();
            if (!release.await(10, TimeUnit.SECONDS)) {
                throw new AiProviderErrorException("test_timeout");
            }
            onDelta.accept("reply");
            return "Slow reply";
        });

        CompletableFuture<SseTestClient.Reply> pending = CompletableFuture.supplyAsync(() -> {
            try {
                return sse.post(streamPath(id), body("slow", null), token);
            } catch (Exception ex) {
                throw new IllegalStateException(ex);
            }
        });
        assertThat(streaming.await(5, TimeUnit.SECONDS)).isTrue();

        // The only pooled connection is free: reads and the delete go through at once (2 s acquisition timeout).
        long started = System.nanoTime();
        assertThat(send("GET", "/api/v1/conversations/" + id + "/messages", null, token).status()).isEqualTo(200);
        assertThat((System.nanoTime() - started) / 1_000_000).isLessThan(1_500);
        assertThat(send("DELETE", "/api/v1/conversations/" + id, null, token).status()).isEqualTo(204);

        release.countDown();
        SseTestClient.Reply reply = pending.get(10, TimeUnit.SECONDS);
        // Closed without done (and without a 500 or stack trace).
        assertThat(reply.status()).isEqualTo(200);
        assertThat(reply.names()).containsExactly("delta", "delta");
        assertThat(reply.raw()).doesNotContain("INTERNAL_ERROR").doesNotContain("Exception");
        assertThat(count(id)).isZero();
    }

    @Test
    void saturatedStreamPoolAnswers503BeforeStreaming() throws Exception {
        String token = register("full");
        String id = conversation(token);
        CountDownLatch running = new CountDownLatch(2);
        script(onDelta -> {
            running.countDown();
            release.await(10, TimeUnit.SECONDS);
            onDelta.accept("done");
            return "done";
        });
        List<CompletableFuture<SseTestClient.Reply>> blocked = List.of(1, 2).stream()
                .map(i -> CompletableFuture.supplyAsync(() -> {
                    try {
                        return sse.post(streamPath(id), body("block " + i, null), token);
                    } catch (Exception ex) {
                        throw new IllegalStateException(ex);
                    }
                })).toList();
        assertThat(running.await(5, TimeUnit.SECONDS)).isTrue();

        SseTestClient.Reply rejected = sse.post(streamPath(id), body("third", null), token);
        assertThat(rejected.status()).isEqualTo(503);
        assertThat(rejected.headers().firstValue("Retry-After")).hasValue("5");
        JsonNode error = objectMapper.readTree(rejected.raw());
        assertThat(error.get("code").asText()).isEqualTo("AI_PROVIDER_BUSY");
        assertThat(error.get("retryAfterSeconds").asLong()).isEqualTo(5);

        release.countDown();
        for (CompletableFuture<SseTestClient.Reply> reply : blocked) {
            assertThat(reply.get(10, TimeUnit.SECONDS).names()).endsWith("done");
        }
        assertThat(count(id)).isEqualTo(4);
    }
}

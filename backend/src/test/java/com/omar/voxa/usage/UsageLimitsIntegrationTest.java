package com.omar.voxa.usage;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.mockingDetails;
import static org.mockito.Mockito.reset;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.AiProviderBusyException;
import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.ai.GeneratedImage;
import com.omar.voxa.support.ApiTestClient;
import com.omar.voxa.support.ApiTestClient.Account;
import com.omar.voxa.support.ApiTestClient.Reply;
import com.omar.voxa.support.MutableClock;
import com.omar.voxa.support.SseTestClient;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Clock;
import java.time.Duration;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicInteger;
import java.util.function.Consumer;
import java.util.stream.IntStream;
import java.util.stream.Stream;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.convention.TestBean;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

/**
 * Spec 008 AC3-AC5, AC7, AC8 and the job 007 carry-forward on the REAL path: Tomcat, Postgres, the local-disk storage,
 * a scripted {@link AiProvider} (never Gemini) and a hand-moved UTC clock. Small limits (3 chats, 2 images per day),
 * 2 streams per user, a 2 s stream deadline. Every rule is checked by reading the counter (GET /me/usage and the table)
 * after the call.
 */
@TestPropertySource(properties = {
        "voxa.image-generation-enabled=true",
        "voxa.limits.chat-per-day=3",
        "voxa.limits.image-per-day=2",
        "voxa.chat.max-concurrent-streams-per-user=2",
        "voxa.chat.stream.deadline=PT2S",
        "voxa.chat.stream.image-deadline=PT3S",
        "voxa.chat.stream.heartbeat=PT0.2S"})
class UsageLimitsIntegrationTest extends PostgresIntegrationTestBase {

    private static final String PASSWORD = "usage-flow-pass-8";
    private static final byte[] PNG = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n', 0, 0, 0, 13, 'I', 'H'};
    private static final Instant ELEVEN_PM = Instant.parse("2026-12-05T23:00:00Z");
    private static final MutableClock CLOCK = new MutableClock(ELEVEN_PM, true);
    private static final Path UPLOADS;

    static {
        try {
            UPLOADS = Files.createTempDirectory("voxa-usage-uploads-");
        } catch (IOException ex) {
            throw new UncheckedIOException(ex);
        }
    }

    @DynamicPropertySource
    static void uploads(DynamicPropertyRegistry registry) {
        registry.add("voxa.storage.uploads-dir", UPLOADS::toString);
    }

    @TestBean
    private Clock clock;

    static Clock clock() {
        return CLOCK;
    }

    @LocalServerPort
    private int port;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private JdbcTemplate jdbc;

    @Autowired
    private InFlightLimits inFlight;

    @MockitoBean
    private AiProvider ai;

    private ApiTestClient api;
    private SseTestClient sse;
    private final CountDownLatch release = new CountDownLatch(1);

    @BeforeEach
    void setUp() {
        CLOCK.set(ELEVEN_PM);
        api = new ApiTestClient(port, objectMapper);
        sse = new SseTestClient(port);
        reset(ai);
        when(ai.chat(anyString(), any())).thenReturn("A reply");
        streams("A streamed ", "reply");
        when(ai.generateImage(anyString())).thenReturn(new GeneratedImage(PNG, "image/png"));
        when(ai.classifyIntent(anyString(), anyString())).thenAnswer(invocation ->
                invocation.<String>getArgument(1).contains("draw") ? "IMAGE" : "TEXT");
    }

    @AfterEach
    void releaseBlocked() {
        release.countDown();
        await().atMost(Duration.ofSeconds(10)).until(() -> inFlight.trackedUsers() == 0);
    }

    // ---- helpers ----

    private interface Script {
        String run(Consumer<String> onDelta) throws Exception;
    }

    private void script(Script script) {
        doAnswer(invocation -> script.run(invocation.getArgument(2))).when(ai).stream(anyString(), any(), any());
    }

    private void streams(String... chunks) {
        script(onDelta -> {
            for (String chunk : chunks) {
                onDelta.accept(chunk);
            }
            return String.join("", chunks);
        });
    }

    private Account user(String name) throws Exception {
        return api.register(name, PASSWORD);
    }

    private static String path(String conversation, String action) {
        return "/api/v1/conversations/" + conversation + "/" + action;
    }

    private JsonNode usage(Account account) throws Exception {
        Reply reply = api.send("GET", "/api/v1/me/usage", null, account.accessToken());
        assertThat(reply.status()).isEqualTo(200);
        return reply.body();
    }

    private int chatUsed(Account account) throws Exception {
        return usage(account).at("/chat/used").asInt();
    }

    private int imageUsed(Account account) throws Exception {
        return usage(account).at("/image/used").asInt();
    }

    private int messages(Account account) {
        return jdbc.queryForObject("select count(*) from messages m join conversations c on c.id = m.conversation_id "
                + "where c.user_id = ?", Integer.class, account.id());
    }

    private long files() throws IOException {
        try (Stream<Path> listed = Files.list(UPLOADS)) {
            return listed.count();
        }
    }

    private int calls(String method) {
        return (int) mockingDetails(ai).getInvocations().stream()
                .filter(i -> i.getMethod().getName().equals(method)).count();
    }

    private void awaitStreamsEnded(Account account) {
        await().atMost(Duration.ofSeconds(10)).until(() -> inFlight.replies(account.id()) == 0);
    }

    private JsonNode json(SseTestClient.Event event) throws IOException {
        return objectMapper.readTree(event.data());
    }

    private void assertDailyLimit(Reply reply, String kind, long retryAfter) {
        assertThat(reply.status()).isEqualTo(429);
        assertThat(reply.header("Content-Type")).startsWith("application/json");
        assertThat(reply.code()).isEqualTo("DAILY_LIMIT_REACHED");
        assertThat(reply.header("Retry-After")).isEqualTo(Long.toString(retryAfter));
        assertThat(reply.body().get("retryAfterSeconds").asLong()).isEqualTo(retryAfter);
        assertThat(reply.body().get("resetsAt").asText()).isEqualTo("2026-12-06T00:00:00Z");
        assertThat(reply.body().get("kind").asText()).isEqualTo(kind);
    }

    private Reply sseAsReply(SseTestClient.Reply reply) throws IOException {
        JsonNode body = reply.headers().firstValue("Content-Type").orElse("").startsWith("application/json")
                ? objectMapper.readTree(reply.raw()) : null;
        return new Reply(reply.status(), body, reply.raw(), reply.headers());
    }

    private <T> CompletableFuture<T> async(java.util.concurrent.Callable<T> call) {
        return CompletableFuture.supplyAsync(() -> {
            try {
                return call.call();
            } catch (Exception ex) {
                throw new IllegalStateException(ex);
            }
        });
    }

    // ---- AC4: over the limit, before any AI call or write ----

    @Test
    void overTheLimitEveryCountedEndpointAnswers429WithTheResetBeforeAnyAiCallOrWrite() throws Exception {
        Account ann = user("ann");
        String id = api.conversation(ann.accessToken());
        UUID done = UUID.randomUUID();
        assertThat(api.send("POST", path(id, "chat"), ApiTestClient.content("one", done), ann.accessToken()).status())
                .isEqualTo(201);
        assertThat(api.send("POST", path(id, "chat"), ApiTestClient.content("two", null), ann.accessToken()).status())
                .isEqualTo(201);
        assertThat(sse.post(path(id, "chat/stream"), ApiTestClient.content("three", null), ann.accessToken()).names())
                .endsWith("done");
        assertThat(api.send("POST", path(id, "image"), ApiTestClient.prompt("a cat", null), ann.accessToken())
                .status()).isEqualTo(201);
        assertThat(api.send("POST", path(id, "assist"), ApiTestClient.content("draw a dog", null), ann.accessToken())
                .body().at("/assistantMessage/type").asText()).isEqualTo("IMAGE");
        JsonNode full = usage(ann);
        assertThat(full.at("/chat/used").asInt()).isEqualTo(3);
        assertThat(full.at("/image/used").asInt()).isEqualTo(2);

        int rows = messages(ann);
        long stored = files();
        int chats = calls("chat");
        int streamsCalled = calls("stream");
        int images = calls("generateImage");
        int classifications = calls("classifyIntent");
        CLOCK.set(ELEVEN_PM);

        assertDailyLimit(api.send("POST", path(id, "chat"), ApiTestClient.content("four", null), ann.accessToken()),
                "CHAT", 3600);
        CLOCK.set(ELEVEN_PM);
        assertDailyLimit(sseAsReply(sse.post(path(id, "chat/stream"), ApiTestClient.content("four", null),
                ann.accessToken())), "CHAT", 3600);
        CLOCK.set(ELEVEN_PM);
        assertDailyLimit(api.send("POST", path(id, "image"), ApiTestClient.prompt("a cow", null), ann.accessToken()),
                "IMAGE", 3600);
        CLOCK.set(ELEVEN_PM);
        // Both kinds used up: /assist refuses before the paid classification (security review), whatever the text.
        assertDailyLimit(api.send("POST", path(id, "assist"), ApiTestClient.content("hello", null),
                ann.accessToken()), "CHAT", 3600);
        CLOCK.set(ELEVEN_PM);
        assertDailyLimit(api.send("POST", path(id, "assist"), ApiTestClient.content("draw a cow", null),
                ann.accessToken()), "CHAT", 3600);
        // The streamed /assist too, before the stream starts, as JSON.
        CLOCK.set(ELEVEN_PM);
        assertDailyLimit(sseAsReply(sse.post(path(id, "assist/stream"), ApiTestClient.content("hi", null),
                ann.accessToken())), "CHAT", 3600);

        assertThat(calls("chat")).isEqualTo(chats);
        assertThat(calls("stream")).isEqualTo(streamsCalled);
        assertThat(calls("generateImage")).isEqualTo(images);
        assertThat(calls("classifyIntent")).isEqualTo(classifications);
        assertThat(messages(ann)).isEqualTo(rows);
        assertThat(files()).isEqualTo(stored);
        assertThat(usage(ann).at("/chat/used").asInt()).isEqualTo(3);

        // Order of checks: 401, 400 and 404 come first; a replay of a completed send is free even at the limit.
        assertThat(api.send("POST", path(id, "chat"), ApiTestClient.content("x", null), null).status()).isEqualTo(401);
        assertThat(api.send("POST", path(id, "chat"), ApiTestClient.content(" ", null), ann.accessToken()).status())
                .isEqualTo(400);
        assertThat(api.send("POST", path(UUID.randomUUID().toString(), "chat"), ApiTestClient.content("x", null),
                ann.accessToken()).code()).isEqualTo("CONVERSATION_NOT_FOUND");
        Reply replay = api.send("POST", path(id, "chat"), ApiTestClient.content("one", done), ann.accessToken());
        assertThat(replay.status()).isEqualTo(201);
        assertThat(sse.post(path(id, "chat/stream"), ApiTestClient.content("one", done), ann.accessToken()).names())
                .containsExactly("done");
        assertThat(chatUsed(ann)).isEqualTo(3);
        assertThat(calls("chat")).isEqualTo(chats);
    }

    @Test
    void aStreamedAssistWhoseIntentIsOverItsLimitEndsWithALimitErrorEvent() throws Exception {
        Account ann = user("half");
        String id = api.conversation(ann.accessToken());
        for (int i = 0; i < 3; i++) {
            api.send("POST", path(id, "chat"), ApiTestClient.content("c" + i, null), ann.accessToken());
        }

        // Images are left, so the stream starts; the TEXT decision then finds the chat limit used up.
        CLOCK.set(ELEVEN_PM);
        SseTestClient.Reply text = sse.post(path(id, "assist/stream"), ApiTestClient.content("hello", null),
                ann.accessToken());
        assertThat(text.status()).isEqualTo(200);
        assertThat(text.names()).containsExactly("error");
        JsonNode error = json(text.last());
        assertThat(error.get("code").asText()).isEqualTo("DAILY_LIMIT_REACHED");
        assertThat(error.get("kind").asText()).isEqualTo("CHAT");
        assertThat(error.get("retryAfterSeconds").asLong()).isEqualTo(3600);
        assertThat(error.get("resetsAt").asText()).isEqualTo("2026-12-06T00:00:00Z");

        // The image path still works for this user.
        SseTestClient.Reply image = sse.post(path(id, "assist/stream"), ApiTestClient.content("draw a fox", null),
                ann.accessToken());
        assertThat(image.names()).containsExactly("pending", "done");
        assertThat(imageUsed(ann)).isEqualTo(1);
        assertThat(chatUsed(ann)).isEqualTo(3);
        awaitStreamsEnded(ann);
    }

    // ---- AC3: per user, per day, per kind ----

    @Test
    void limitsArePerUserAndStartAgainAtUtcMidnight() throws Exception {
        CLOCK.set(Instant.parse("2026-12-05T23:59:50Z"));
        Account ann = user("day");
        Account bob = user("other");
        String id = api.conversation(ann.accessToken());
        for (int i = 0; i < 3; i++) {
            assertThat(api.send("POST", path(id, "chat"), ApiTestClient.content("c" + i, null), ann.accessToken())
                    .status()).isEqualTo(201);
        }
        CLOCK.set(Instant.parse("2026-12-05T23:59:59Z"));
        Reply refused = api.send("POST", path(id, "chat"), ApiTestClient.content("late", null), ann.accessToken());
        assertThat(refused.code()).isEqualTo("DAILY_LIMIT_REACHED");
        assertThat(refused.header("Retry-After")).isEqualTo("1");

        // Another user and the image counter are untouched.
        assertThat(chatUsed(bob)).isZero();
        assertThat(imageUsed(ann)).isZero();
        String bobs = api.conversation(bob.accessToken());
        assertThat(api.send("POST", path(bobs, "chat"), ApiTestClient.content("hi", null), bob.accessToken())
                .status()).isEqualTo(201);

        CLOCK.set(Instant.parse("2026-12-06T00:00:00Z"));
        JsonNode nextDay = usage(ann);
        assertThat(nextDay.get("date").asText()).isEqualTo("2026-12-06");
        assertThat(nextDay.get("resetsAt").asText()).isEqualTo("2026-12-07T00:00:00Z");
        assertThat(nextDay.at("/chat/used").asInt()).isZero();
        assertThat(api.send("POST", path(id, "chat"), ApiTestClient.content("new day", null), ann.accessToken())
                .status()).isEqualTo(201);
        assertThat(chatUsed(ann)).isEqualTo(1);
        assertThat(jdbc.queryForObject("select count(*) from usage_counters where user_id = ?", Integer.class,
                ann.id())).isEqualTo(2);
    }

    // ---- AC5: what counts ----

    @Test
    void failedCallsCountNothingAndSuccessCountsOne() throws Exception {
        Account ann = user("rules");
        String id = api.conversation(ann.accessToken());

        when(ai.chat(anyString(), any())).thenThrow(new AiProviderErrorException("http_500"))
                .thenThrow(new AiProviderBusyException(Duration.ofSeconds(9))).thenReturn("fine");
        assertThat(api.send("POST", path(id, "chat"), ApiTestClient.content("a", null), ann.accessToken()).status())
                .isEqualTo(502);
        assertThat(api.send("POST", path(id, "chat"), ApiTestClient.content("b", null), ann.accessToken()).status())
                .isEqualTo(503);
        assertThat(chatUsed(ann)).isZero();
        assertThat(api.send("POST", path(id, "chat"), ApiTestClient.content("c", null), ann.accessToken()).status())
                .isEqualTo(201);
        assertThat(chatUsed(ann)).isEqualTo(1);

        // Streams: a blank answer, a mid-stream error.
        script(onDelta -> "  ");
        assertThat(sse.post(path(id, "chat/stream"), ApiTestClient.content("d", null), ann.accessToken()).names())
                .containsExactly("error");
        script(onDelta -> {
            onDelta.accept("Part");
            throw new AiProviderErrorException("finish_safety");
        });
        assertThat(sse.post(path(id, "chat/stream"), ApiTestClient.content("e", null), ann.accessToken()).names())
                .containsExactly("delta", "error");
        awaitStreamsEnded(ann);
        assertThat(chatUsed(ann)).isEqualTo(1);

        // Images: blocked or invalid output stores nothing and counts nothing.
        when(ai.generateImage(anyString())).thenThrow(new AiProviderErrorException("finish_image_safety"))
                .thenReturn(new GeneratedImage("<svg/>".getBytes(), "image/png"));
        assertThat(api.send("POST", path(id, "image"), ApiTestClient.prompt("x", null), ann.accessToken()).status())
                .isEqualTo(502);
        assertThat(api.send("POST", path(id, "image"), ApiTestClient.prompt("x", null), ann.accessToken()).status())
                .isEqualTo(502);
        assertThat(imageUsed(ann)).isZero();
        assertThat(messages(ann)).isEqualTo(2);
    }

    @Test
    void aClientThatLeavesAfterADeltaPaysButLeavingBeforeAnyDeltaDoesNot() throws Exception {
        Account ann = user("leaves");
        String id = api.conversation(ann.accessToken());
        // No delta for up to 10 s (far past the 2 s deadline); the client leaves after the first keepalive.
        script(onDelta -> {
            Thread.sleep(10_000);
            onDelta.accept("late");
            return "late";
        });
        sse.postAndDisconnectAfter(path(id, "chat/stream"), ApiTestClient.content("early", null), ann.accessToken(),
                ":keepalive");
        // Ended by the failed heartbeat write (the client), well before the 2 s deadline.
        await().atMost(Duration.ofMillis(1_500)).until(() -> inFlight.replies(ann.id()) == 0);
        assertThat(chatUsed(ann)).isZero();

        // One delta reaches the client, which then leaves: the provider already produced it, so the unit is kept
        // (round 2 rule; nothing is written).
        script(onDelta -> {
            onDelta.accept("word0 ");
            Thread.sleep(10_000);
            return "never";
        });
        sse.postAndDisconnectAfter(path(id, "chat/stream"), ApiTestClient.content("long", null), ann.accessToken(),
                "word0 ");
        await().atMost(Duration.ofMillis(1_500)).until(() -> inFlight.replies(ann.id()) == 0);
        assertThat(chatUsed(ann)).isEqualTo(1);
        assertThat(messages(ann)).isZero();
    }

    /**
     * Stage 9 (008 security LOW): our deadline (or the SSE timeout) after a delta reached the client keeps the unit,
     * like a client that leaves after a delta, so a reply that runs past the deadline is not free. Before any delta,
     * and when the conversation is deleted during the stream, nothing is counted.
     */
    @Test
    void ourDeadlineAfterADeltaKeepsTheUnitButBeforeAnyDeltaOrForADeletedConversationCountsNothing() throws Exception {
        Account ann = user("ends");
        String id = api.conversation(ann.accessToken());

        script(onDelta -> {
            Thread.sleep(30_000);
            return "never";
        });
        SseTestClient.Reply silent = sse.post(path(id, "chat/stream"), ApiTestClient.content("quiet", null),
                ann.accessToken());
        assertThat(silent.names()).containsExactly("error");
        awaitStreamsEnded(ann);
        assertThat(chatUsed(ann)).isZero();

        script(onDelta -> {
            onDelta.accept("Thinking");
            Thread.sleep(30_000);
            return "never";
        });
        SseTestClient.Reply late = sse.post(path(id, "chat/stream"), ApiTestClient.content("stall", null),
                ann.accessToken());
        assertThat(late.names()).containsExactly("delta", "error");
        awaitStreamsEnded(ann);
        assertThat(chatUsed(ann)).isEqualTo(1);
        assertThat(messages(ann)).isZero();

        CountDownLatch streaming = new CountDownLatch(1);
        script(onDelta -> {
            onDelta.accept("Slow");
            streaming.countDown();
            release.await(10, TimeUnit.SECONDS);
            return "Slow reply";
        });
        CompletableFuture<SseTestClient.Reply> pending = async(() -> sse.post(path(id, "chat/stream"),
                ApiTestClient.content("slow", null), ann.accessToken()));
        assertThat(streaming.await(5, TimeUnit.SECONDS)).isTrue();
        assertThat(api.send("DELETE", "/api/v1/conversations/" + id, null, ann.accessToken()).status())
                .isEqualTo(204);
        release.countDown();
        assertThat(pending.get(10, TimeUnit.SECONDS).names()).doesNotContain("done");
        awaitStreamsEnded(ann);
        assertThat(chatUsed(ann)).isEqualTo(1);
        assertThat(jdbc.queryForObject("select coalesce(sum(chat_count), 0) from usage_counters where user_id = ?",
                Integer.class, ann.id())).isEqualTo(1);
    }

    @Test
    void assistCountsTheResolvedKindAndAFailedClassificationCountsChat() throws Exception {
        Account ann = user("assist");
        String id = api.conversation(ann.accessToken());

        api.send("POST", path(id, "assist"), ApiTestClient.content("draw a boat", null), ann.accessToken());
        assertThat(imageUsed(ann)).isEqualTo(1);
        assertThat(chatUsed(ann)).isZero();

        api.send("POST", path(id, "assist"), ApiTestClient.content("hello", null), ann.accessToken());
        assertThat(chatUsed(ann)).isEqualTo(1);

        sse.post(path(id, "assist/stream"), ApiTestClient.content("hello again", null), ann.accessToken());
        awaitStreamsEnded(ann);
        assertThat(chatUsed(ann)).isEqualTo(2);

        when(ai.classifyIntent(anyString(), anyString())).thenThrow(new AiProviderErrorException("timeout"));
        Reply fallback = api.send("POST", path(id, "assist"), ApiTestClient.content("draw anyway", null),
                ann.accessToken());
        assertThat(fallback.body().at("/assistantMessage/type").asText()).isEqualTo("TEXT");
        assertThat(chatUsed(ann)).isEqualTo(3);
        assertThat(imageUsed(ann)).isEqualTo(1);
    }

    // ---- AC7 ----

    @Test
    void usageNeedsAuthAndHasTheDocumentedShapeWithoutCreatingARow() throws Exception {
        assertThat(api.send("GET", "/api/v1/me/usage", null, null).status()).isEqualTo(401);
        Account ann = user("shape");

        JsonNode usage = usage(ann);

        assertThat(usage.get("imageGenerationEnabled").asBoolean()).isTrue();
        assertThat(usage.get("date").asText()).isEqualTo("2026-12-05");
        assertThat(usage.get("resetsAt").asText()).isEqualTo("2026-12-06T00:00:00Z");
        assertThat(usage.get("chat").toString()).isEqualTo("{\"used\":0,\"limit\":3}");
        assertThat(usage.get("image").toString()).isEqualTo("{\"used\":0,\"limit\":2}");
        assertThat(jdbc.queryForObject("select count(*) from usage_counters where user_id = ?", Integer.class,
                ann.id())).isZero();
    }

    // ---- AC8: per-user stream cap ----

    @Test
    void aThirdConcurrentStreamIs429WithoutQuotaAndSlotsFreeOnEveryEnd() throws Exception {
        Account ann = user("cap");
        Account bob = user("free");
        String id = api.conversation(ann.accessToken());
        CountDownLatch running = new CountDownLatch(2);
        script(onDelta -> {
            running.countDown();
            release.await(10, TimeUnit.SECONDS);
            onDelta.accept("done");
            return "done";
        });
        List<CompletableFuture<SseTestClient.Reply>> blocked = List.of(1, 2).stream()
                .map(i -> async(() -> sse.post(path(id, "chat/stream"), ApiTestClient.content("b" + i, null),
                        ann.accessToken()))).toList();
        assertThat(running.await(5, TimeUnit.SECONDS)).isTrue();
        assertThat(inFlight.replies(ann.id())).isEqualTo(2);
        assertThat(chatUsed(ann)).isEqualTo(2);

        SseTestClient.Reply third = sse.post(path(id, "chat/stream"), ApiTestClient.content("third", null),
                ann.accessToken());
        assertThat(third.status()).isEqualTo(429);
        assertThat(third.headers().firstValue("Retry-After")).hasValue("3");
        JsonNode error = objectMapper.readTree(third.raw());
        assertThat(error.get("code").asText()).isEqualTo("TOO_MANY_STREAMS");
        assertThat(error.get("message").asText()).isEqualTo("One reply at a time. Try again in a moment.");
        assertThat(error.get("retryAfterSeconds").asLong()).isEqualTo(3);
        // The refused stream reserved nothing; the same applies to /assist/stream.
        assertThat(chatUsed(ann)).isEqualTo(2);
        assertThat(sse.post(path(id, "assist/stream"), ApiTestClient.content("x", null), ann.accessToken()).status())
                .isEqualTo(429);

        // Another user is unaffected.
        streams("Bob's", " reply");
        String bobs = api.conversation(bob.accessToken());
        assertThat(sse.post(path(bobs, "chat/stream"), ApiTestClient.content("hi", null), bob.accessToken()).names())
                .endsWith("done");

        release.countDown();
        for (CompletableFuture<SseTestClient.Reply> reply : blocked) {
            assertThat(reply.get(10, TimeUnit.SECONDS).names()).endsWith("done");
        }
        awaitStreamsEnded(ann);
        assertThat(chatUsed(ann)).isEqualTo(2);

        // Error, disconnect and deadline each free the slot (no leak: two more streams fit afterwards).
        script(onDelta -> {
            throw new AiProviderErrorException("http_500");
        });
        sse.post(path(id, "chat/stream"), ApiTestClient.content("err", null), ann.accessToken());
        awaitStreamsEnded(ann);
        script(onDelta -> {
            for (int i = 0; i < 400; i++) {
                onDelta.accept("w" + i + " ");
                Thread.sleep(20);
            }
            return "all";
        });
        sse.postAndDisconnectAfter(path(id, "chat/stream"), ApiTestClient.content("gone", null), ann.accessToken(),
                "w1 ");
        awaitStreamsEnded(ann);
        script(onDelta -> {
            Thread.sleep(30_000);
            return "never";
        });
        sse.post(path(id, "chat/stream"), ApiTestClient.content("late", null), ann.accessToken());
        awaitStreamsEnded(ann);
        assertThat(inFlight.trackedUsers()).isZero();
        // The client that left after deltas paid for them (round 2); the error and the deadline did not.
        assertThat(chatUsed(ann)).isEqualTo(3);
    }

    @Test
    void parallelSendsWithOneClientIdRunAtMostTheCapAndEveryPaidAnswerCounts() throws Exception {
        Account ann = user("twins");
        String id = api.conversation(ann.accessToken());
        UUID clientId = UUID.randomUUID();
        CountDownLatch running = new CountDownLatch(2);
        AtomicInteger answered = new AtomicInteger();
        when(ai.chat(anyString(), any())).thenAnswer(invocation -> {
            running.countDown();
            release.await(10, TimeUnit.SECONDS);
            answered.incrementAndGet();
            return "Twin reply";
        });

        List<CompletableFuture<Reply>> sends = IntStream.range(0, 10).mapToObj(i -> async(() -> api.send("POST",
                path(id, "chat"), ApiTestClient.content("same", clientId), ann.accessToken()))).toList();
        assertThat(running.await(5, TimeUnit.SECONDS)).isTrue();
        // While two provider calls run, every other send is refused by the shared reply cap before any AI call.
        await().atMost(Duration.ofSeconds(10)).until(() -> sends.stream().filter(CompletableFuture::isDone).count()
                == 8);
        release.countDown();

        List<Reply> replies = new java.util.ArrayList<>();
        for (CompletableFuture<Reply> send : sends) {
            replies.add(send.get(10, TimeUnit.SECONDS));
        }
        List<Reply> refused = replies.stream().filter(r -> r.status() == 429).toList();
        List<Reply> created = replies.stream().filter(r -> r.status() == 201).toList();
        assertThat(refused).hasSize(8).allSatisfy(r -> assertThat(r.code()).isEqualTo("TOO_MANY_STREAMS"));
        assertThat(created).hasSize(2);
        // One turn is stored; the twin returns it. Both answers were paid for, so both count.
        assertThat(created.get(0).body().at("/userMessage/id").asText())
                .isEqualTo(created.get(1).body().at("/userMessage/id").asText());
        assertThat(calls("chat")).isEqualTo(2);
        assertThat(chatUsed(ann)).isEqualTo(answered.get()).isEqualTo(2);
        assertThat(messages(ann)).isEqualTo(2);
        assertThat(inFlight.replies(ann.id())).isZero();
    }

    // ---- job 007 carry-forward: one paid image call per user at a time ----

    @Test
    void aSecondImageWhileTheFirstIsPaidForIsRefusedAndARetryAfterADisconnectNeverPaysTwice() throws Exception {
        Account ann = user("paid");
        String id = api.conversation(ann.accessToken());
        CountDownLatch generating = new CountDownLatch(1);
        when(ai.generateImage(anyString())).thenAnswer(invocation -> {
            generating.countDown();
            release.await(10, TimeUnit.SECONDS);
            return new GeneratedImage(PNG, "image/png");
        });
        UUID turn = UUID.randomUUID();

        // The client leaves while the image is being generated (after the pending event and a heartbeat); the paid
        // call goes on.
        String read = sse.postAndDisconnectAfter(path(id, "assist/stream"), ApiTestClient.content("draw a hen", turn),
                ann.accessToken(), ":keepalive");
        assertThat(read).contains("event:pending");
        assertThat(generating.await(5, TimeUnit.SECONDS)).isTrue();
        await().atMost(Duration.ofSeconds(5)).until(() -> inFlight.replies(ann.id()) == 0);
        assertThat(inFlight.images(ann.id())).isEqualTo(1);

        // The retry of the same turn while it runs: refused, no second image call.
        SseTestClient.Reply retry = sse.post(path(id, "assist/stream"), ApiTestClient.content("draw a hen", turn),
                ann.accessToken());
        assertThat(retry.names()).containsExactly("error");
        assertThat(json(retry.last()).get("code").asText()).isEqualTo("IMAGE_IN_PROGRESS");
        assertThat(json(retry.last()).get("retryAfterSeconds").asLong()).isEqualTo(5);
        Reply direct = api.send("POST", path(id, "image"), ApiTestClient.prompt("a hen", null), ann.accessToken());
        assertThat(direct.status()).isEqualTo(429);
        assertThat(direct.code()).isEqualTo("IMAGE_IN_PROGRESS");
        assertThat(direct.header("Retry-After")).isEqualTo("5");
        assertThat(calls("generateImage")).isEqualTo(1);

        release.countDown();
        await().atMost(Duration.ofSeconds(10)).until(() -> inFlight.images(ann.id()) == 0);
        // The paid image was stored and counted once; the retry now replays it.
        assertThat(imageUsed(ann)).isEqualTo(1);
        SseTestClient.Reply replay = sse.post(path(id, "assist/stream"), ApiTestClient.content("draw a hen", turn),
                ann.accessToken());
        assertThat(replay.names()).containsExactly("done");
        assertThat(json(replay.last()).at("/assistantMessage/type").asText()).isEqualTo("IMAGE");
        assertThat(calls("generateImage")).isEqualTo(1);
        assertThat(imageUsed(ann)).isEqualTo(1);
        assertThat(files()).isPositive();
    }
}

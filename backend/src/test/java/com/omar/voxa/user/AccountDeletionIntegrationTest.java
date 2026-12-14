package com.omar.voxa.user;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.doAnswer;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.reset;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.ai.GeneratedImage;
import com.omar.voxa.storage.StorageService;
import com.omar.voxa.support.ApiTestClient;
import com.omar.voxa.support.ApiTestClient.Account;
import com.omar.voxa.support.ApiTestClient.Reply;
import com.omar.voxa.support.SseTestClient;
import com.omar.voxa.usage.InFlightLimits;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.time.Duration;
import java.util.ArrayList;
import java.util.LinkedHashMap;
import java.util.List;
import java.util.Map;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.function.Consumer;
import org.junit.jupiter.api.AfterEach;
import org.junit.jupiter.api.Assumptions;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.annotation.DirtiesContext;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;

/**
 * Spec 008 AC20-AC24 and the log half of AC12/AC23 on the REAL path: Tomcat, Postgres, the local-disk storage in a temp
 * directory, a scripted {@link AiProvider}. Every table is queried by the deleted user's id; a second user's rows and
 * files are compared before and after. Logs run with the app at DEBUG and Hibernate at TRACE; sentinels for the email,
 * password, prompts, replies and tokens must appear in no line, while positive checks prove the loggers wrote.
 */
@ExtendWith(OutputCaptureExtension.class)
@DirtiesContext
@TestPropertySource(properties = {
        "voxa.image-generation-enabled=true",
        "voxa.limits.chat-per-day=3",
        "voxa.support-email=privacy@voxa.test",
        "voxa.chat.stream.heartbeat=PT0.2S",
        "logging.level.com.omar.voxa=DEBUG",
        "logging.level.org.springframework.web=DEBUG",
        "logging.level.org.springframework.security=DEBUG",
        "logging.level.org.hibernate=TRACE",
        "logging.level.org.springframework.jdbc=TRACE"})
class AccountDeletionIntegrationTest extends PostgresIntegrationTestBase {

    private static final String PASSWORD = "SENTINEL-PASS-d41e";
    private static final String CONTENT = "SENTINEL-USER-77ab";
    private static final String REPLY = "SENTINEL-REPLY-5c2d";
    private static final String PROMPT = "SENTINEL-PROMPT-e0f9";
    private static final byte[] PNG = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n', 0, 0, 0, 13, 'I', 'H'};
    private static final Path UPLOADS;

    static {
        try {
            UPLOADS = Files.createTempDirectory("voxa-deletion-uploads-");
        } catch (IOException ex) {
            throw new UncheckedIOException(ex);
        }
    }

    @DynamicPropertySource
    static void uploads(DynamicPropertyRegistry registry) {
        registry.add("voxa.storage.uploads-dir", UPLOADS::toString);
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

    @MockitoSpyBean
    private StorageService storage;

    private ApiTestClient api;
    private SseTestClient sse;
    private final List<String> emails = new ArrayList<>();
    private final List<String> tokens = new ArrayList<>();
    private final CountDownLatch release = new CountDownLatch(1);

    @BeforeEach
    void setUp() {
        api = new ApiTestClient(port, objectMapper);
        sse = new SseTestClient(port);
        reset(ai, storage);
        when(ai.chat(anyString(), any())).thenReturn(REPLY);
        when(ai.generateImage(anyString())).thenReturn(new GeneratedImage(PNG, "image/png"));
        when(ai.classifyIntent(anyString(), anyString())).thenReturn("TEXT");
        doAnswer(invocation -> {
            Consumer<String> onDelta = invocation.getArgument(2);
            onDelta.accept(REPLY);
            return REPLY;
        }).when(ai).stream(anyString(), any(), any());
    }

    @AfterEach
    void releaseBlocked() {
        release.countDown();
        await().atMost(Duration.ofSeconds(10)).until(() -> inFlight.trackedUsers() == 0);
    }

    // ---- helpers ----

    private Account user(String name) throws Exception {
        String email = "sentinel-email-" + UUID.randomUUID() + "@example.com";
        Account account = api.register(email, name, PASSWORD);
        emails.add(email);
        tokens.add(account.accessToken());
        tokens.add(account.refreshToken());
        return account;
    }

    /** Conversations with text and image turns, usage counters and three sessions. */
    private List<String> withData(Account account) throws Exception {
        String text = api.conversation(account.accessToken());
        assertThat(api.send("POST", "/api/v1/conversations/" + text + "/chat", ApiTestClient.content(CONTENT, null),
                account.accessToken()).status()).isEqualTo(201);
        String images = api.conversation(account.accessToken());
        for (int i = 0; i < 2; i++) {
            assertThat(api.send("POST", "/api/v1/conversations/" + images + "/image",
                    ApiTestClient.prompt(PROMPT + i, null), account.accessToken()).status()).isEqualTo(201);
        }
        for (int i = 0; i < 2; i++) {
            Reply login = api.login(account.email(), PASSWORD);
            tokens.add(login.body().get("accessToken").asText());
            tokens.add(login.body().get("refreshToken").asText());
        }
        return List.of(text, images);
    }

    /** Rows per table that belong to {@code userId} (messages through its conversations). */
    private Map<String, Integer> rows(UUID userId, List<String> conversations) {
        Map<String, Integer> rows = new LinkedHashMap<>();
        rows.put("users", count("select count(*) from users where id = ?", userId));
        rows.put("refresh_tokens", count("select count(*) from refresh_tokens where user_id = ?", userId));
        rows.put("conversations", count("select count(*) from conversations where user_id = ?", userId));
        rows.put("images", count("select count(*) from images where user_id = ?", userId));
        rows.put("usage_counters", count("select count(*) from usage_counters where user_id = ?", userId));
        int messages = 0;
        for (String conversation : conversations) {
            messages += count("select count(*) from messages where conversation_id = ?::uuid", conversation);
        }
        rows.put("messages", messages);
        return rows;
    }

    private int count(String sql, Object arg) {
        return jdbc.queryForObject(sql, Integer.class, arg);
    }

    private List<Path> files(UUID userId) {
        return jdbc.queryForList("select storage_key from images where user_id = ?", String.class, userId).stream()
                .map(UPLOADS::resolve).toList();
    }

    private Reply delete(Account account, String password) throws Exception {
        return api.send("DELETE", "/api/v1/me", "{\"password\":\"" + password + "\"}", account.accessToken());
    }

    // ---- tests ----

    @Test
    void deletingAnAccountRemovesEveryRowAndFileOfThatUserOnly(CapturedOutput output) throws Exception {
        Account ann = user("Ann");
        Account bob = user("Bob");
        List<String> annConversations = withData(ann);
        List<String> bobConversations = withData(bob);
        List<Path> annFiles = files(ann.id());
        List<Path> bobFiles = files(bob.id());
        String annImage = jdbc.queryForObject("select id::text from images where user_id = ? limit 1", String.class,
                ann.id());
        Map<String, Integer> annBefore = rows(ann.id(), annConversations);
        Map<String, Integer> bobBefore = rows(bob.id(), bobConversations);
        assertThat(annBefore).containsEntry("refresh_tokens", 3).containsEntry("images", 2)
                .containsEntry("messages", 6).containsEntry("usage_counters", 1);
        assertThat(annFiles).hasSize(2).allMatch(Files::exists);

        // Wrong or missing password: nothing deleted.
        Reply wrong = delete(ann, "not-the-password");
        assertThat(wrong.status()).isEqualTo(403);
        assertThat(wrong.code()).isEqualTo("PASSWORD_INCORRECT");
        assertThat(api.send("DELETE", "/api/v1/me", "{\"password\":\"  \"}", ann.accessToken()).status())
                .isEqualTo(400);
        assertThat(api.send("DELETE", "/api/v1/me", "{}", ann.accessToken()).status()).isEqualTo(400);
        assertThat(rows(ann.id(), annConversations)).isEqualTo(annBefore);

        Reply deleted = delete(ann, PASSWORD);
        assertThat(deleted.status()).isEqualTo(204);
        assertThat(deleted.raw()).isEmpty();

        assertThat(rows(ann.id(), annConversations)).allSatisfy((table, count) -> assertThat(count)
                .as(table).isZero());
        assertThat(annFiles).noneMatch(Files::exists);
        assertThat(rows(bob.id(), bobConversations)).isEqualTo(bobBefore);
        assertThat(bobFiles).hasSize(2).allMatch(Files::exists);

        // The old access token is refused everywhere, like any invalid token; so is the old refresh token.
        List<Reply> refused = List.of(
                api.send("GET", "/api/v1/me", null, ann.accessToken()),
                api.send("GET", "/api/v1/conversations", null, ann.accessToken()),
                api.send("POST", "/api/v1/conversations", null, ann.accessToken()),
                api.send("GET", "/api/v1/me/usage", null, ann.accessToken()),
                api.send("GET", "/api/v1/images", null, ann.accessToken()),
                api.send("GET", "/api/v1/images/" + annImage, null, ann.accessToken()),
                api.send("POST", "/api/v1/conversations/" + annConversations.get(0) + "/chat",
                        ApiTestClient.content("again", null), ann.accessToken()),
                delete(ann, PASSWORD));
        for (Reply reply : refused) {
            assertThat(reply.status()).isEqualTo(401);
            assertThat(reply.rawWithoutTimestamp()).isEqualTo(refused.get(0).rawWithoutTimestamp());
            assertThat(reply.code()).isEqualTo("TOKEN_INVALID");
        }
        Reply refresh = api.send("POST", "/api/v1/auth/refresh", "{\"refreshToken\":\"" + ann.refreshToken() + "\"}",
                null);
        assertThat(refresh.status()).isEqualTo(401);
        assertThat(refresh.code()).isEqualTo("TOKEN_INVALID");
        assertThat(api.send("GET", "/api/v1/me", null, bob.accessToken()).status()).isEqualTo(200);

        // The same email can register again and starts empty.
        Account again = api.register(ann.email(), "Ann", PASSWORD);
        tokens.add(again.accessToken());
        tokens.add(again.refreshToken());
        assertThat(again.id()).isNotEqualTo(ann.id());
        assertThat(api.send("GET", "/api/v1/conversations", null, again.accessToken()).body().get("items").size())
                .isZero();
        assertThat(api.send("GET", "/api/v1/me/usage", null, again.accessToken()).body().at("/image/used").asInt())
                .isZero();

        assertNoSecretsLogged(output);
        assertThat(output.getAll()).contains("Account " + ann.id() + " deleted: 2 image files removed, 0 not removed")
                .contains("Account deletion refused for user " + ann.id() + ": wrong password");
    }

    @Test
    void aFailedTransactionDeletesNoRowAndNoFile() throws Exception {
        Account ann = user("Rol");
        List<String> conversations = withData(ann);
        Map<String, Integer> before = rows(ann.id(), conversations);
        List<Path> files = files(ann.id());
        // Fails inside the transaction, after the cascade has already removed image rows.
        jdbc.execute("CREATE OR REPLACE FUNCTION test_fail_image_delete() RETURNS trigger LANGUAGE plpgsql AS "
                + "$$ BEGIN IF OLD.user_id = '" + ann.id() + "' THEN RAISE EXCEPTION 'test rollback'; END IF; "
                + "RETURN OLD; END $$");
        jdbc.execute("CREATE TRIGGER test_fail_image_delete AFTER DELETE ON images FOR EACH ROW "
                + "EXECUTE FUNCTION test_fail_image_delete()");
        try {
            Reply failed = delete(ann, PASSWORD);
            assertThat(failed.status()).isEqualTo(500);
            assertThat(failed.code()).isEqualTo("INTERNAL_ERROR");
            assertThat(rows(ann.id(), conversations)).isEqualTo(before);
            assertThat(files).hasSize(2).allMatch(Files::exists);
            assertThat(api.send("GET", "/api/v1/me", null, ann.accessToken()).status()).isEqualTo(200);
        } finally {
            jdbc.execute("DROP TRIGGER IF EXISTS test_fail_image_delete ON images");
            jdbc.execute("DROP FUNCTION IF EXISTS test_fail_image_delete()");
        }
        assertThat(delete(ann, PASSWORD).status()).isEqualTo(204);
        assertThat(files).noneMatch(Files::exists);
    }

    @Test
    void aStorageFailureNeverFailsTheDeletion(CapturedOutput output) throws Exception {
        Account ann = user("Sto");
        List<String> conversations = withData(ann);
        doThrow(new StorageService.StorageException("delete_failed", null)).when(storage).delete(anyString());

        assertThat(delete(ann, PASSWORD).status()).isEqualTo(204);

        assertThat(rows(ann.id(), conversations)).allSatisfy((table, count) -> assertThat(count).isZero());
        assertThat(output.getAll()).contains("Image file of a deleted account could not be removed: StorageException")
                .contains("Account " + ann.id() + " deleted: 0 image files removed, 2 not removed");
        assertNoSecretsLogged(output);
    }

    @Test
    void aStreamRunningDuringTheDeletionEndsWithoutWriting() throws Exception {
        Account ann = user("Run");
        String conversation = api.conversation(ann.accessToken());
        CountDownLatch streaming = new CountDownLatch(1);
        doAnswer(invocation -> {
            Consumer<String> onDelta = invocation.getArgument(2);
            onDelta.accept("Slow ");
            streaming.countDown();
            release.await(10, TimeUnit.SECONDS);
            return "Slow " + REPLY;
        }).when(ai).stream(anyString(), any(), any());
        CompletableFuture<SseTestClient.Reply> pending = CompletableFuture.supplyAsync(() -> {
            try {
                return sse.post("/api/v1/conversations/" + conversation + "/chat/stream",
                        ApiTestClient.content(CONTENT, null), ann.accessToken());
            } catch (Exception ex) {
                throw new IllegalStateException(ex);
            }
        });
        assertThat(streaming.await(5, TimeUnit.SECONDS)).isTrue();

        assertThat(delete(ann, PASSWORD).status()).isEqualTo(204);
        release.countDown();

        assertThat(pending.get(10, TimeUnit.SECONDS).names()).doesNotContain("done");
        await().atMost(Duration.ofSeconds(5)).until(() -> inFlight.replies(ann.id()) == 0);
        assertThat(rows(ann.id(), List.of(conversation))).allSatisfy((table, count) -> assertThat(count).isZero());
    }

    @Test
    void limitsAndThrottlingLogNoContentOrCredentials(CapturedOutput output) throws Exception {
        Account ann = user("Lim");
        String conversation = api.conversation(ann.accessToken());
        String chat = "/api/v1/conversations/" + conversation + "/chat";
        // A failed AI call gives its unit back; three successes use the day up; the fourth is 429.
        when(ai.chat(anyString(), any())).thenThrow(new AiProviderErrorException("http_500")).thenReturn(REPLY);
        assertThat(api.send("POST", chat, ApiTestClient.content(CONTENT, null), ann.accessToken()).status())
                .isEqualTo(502);
        for (int i = 0; i < 3; i++) {
            assertThat(api.send("POST", chat, ApiTestClient.content(CONTENT + i, null), ann.accessToken()).status())
                    .isEqualTo(201);
        }
        assertThat(api.send("POST", chat, ApiTestClient.content(CONTENT, null), ann.accessToken()).code())
                .isEqualTo("DAILY_LIMIT_REACHED");
        for (int i = 0; i < 6; i++) {
            api.login(ann.email(), PASSWORD + "-wrong");
        }
        assertThat(api.login(ann.email(), PASSWORD).code()).isEqualTo("RATE_LIMITED");

        assertNoSecretsLogged(output);
        assertThat(output.getAll()).contains("Daily CHAT limit reached for user " + ann.id())
                .contains("Account locked for one source after 5 failed attempts")
                .contains("Auth attempt throttled: account locked")
                .contains("AI provider error: http_500");
    }

    @Test
    void thePublicDeletionPageNeedsNoTokenAndNamesTheSupportAddress() throws Exception {
        Reply page = api.send("GET", "/account-deletion", null, null);

        assertThat(page.status()).isEqualTo(200);
        assertThat(page.header("Content-Type")).startsWith("text/html");
        assertThat(page.header("X-Content-Type-Options")).isEqualTo("nosniff");
        assertThat(page.header("Cache-Control")).isEqualTo("public, max-age=300");
        assertThat(page.header("Set-Cookie")).isNull();
        assertThat(page.raw()).contains("Voxa").contains("privacy@voxa.test").contains("Delete account")
                .contains("What is deleted").contains("What is kept").doesNotContainIgnoringCase("<script");
        // Static: the same page whatever is asked, so it reveals nothing about any account.
        assertThat(api.send("GET", "/account-deletion?email=someone@example.com", null, null).raw())
                .isEqualTo(page.raw());
    }

    /** Spec 010 AC16: the phrases the privacy policy and both public pages must share, word for word. */
    private static final List<String> SHARED_LEGAL_PHRASES = List.of(
            "email address, display name",
            "generated images",
            "Daily usage counts",
            "Reports you sent",
            "AI consent",
            "Google Gemini",
            "On the free Gemini API tier, Google may use this content to improve its products and human reviewers "
                    + "may read it",
            "Voxa never receives or stores voice recordings",
            "a fixed amount of log (50 MB)",
            "Database backups are kept only as long as the hosting provider's backup period",
            "Profile",
            "Delete account",
            "deleted within 30 days of the request",
            "support address");

    @Test
    void legalPagesAgreeWithThePrivacyPolicyDoc() throws Exception {
        Path doc = Path.of("..", "docs", "privacy-policy.md");
        // The doc sits outside backend/: present in a checkout and in the documented docker run (repo mounted).
        if (!Files.exists(doc)) {
            assertThat(System.getenv("CI")).as("docs/privacy-policy.md must exist in CI").isNull();
            Assumptions.abort("docs/privacy-policy.md is not visible from " + Path.of("").toAbsolutePath());
        }
        Reply privacy = api.send("GET", "/privacy", null, null);
        assertThat(privacy.status()).isEqualTo(200);
        assertThat(privacy.header("Content-Type")).startsWith("text/html");
        assertThat(privacy.header("X-Content-Type-Options")).isEqualTo("nosniff");
        assertThat(privacy.header("Set-Cookie")).isNull();
        assertThat(privacy.raw()).contains("mailto:privacy@voxa.test").doesNotContainIgnoringCase("<script")
                .contains("deleted 30 days after its day");
        Reply deletion = api.send("GET", "/account-deletion", null, null);

        String docText = plain(Files.readString(doc));
        String privacyText = plain(privacy.raw());
        String deletionText = plain(deletion.raw());
        for (String phrase : SHARED_LEGAL_PHRASES) {
            assertThat(docText).as("docs/privacy-policy.md").contains(phrase);
            assertThat(privacyText).as("/privacy").contains(phrase);
            assertThat(deletionText).as("/account-deletion").contains(phrase);
        }
        // Negative control: a phrase that is in none of them is not found by the same normalisation.
        assertThat(docText + privacyText + deletionText).doesNotContain("Voxa sells your data");
    }

    /** Text without HTML tags and markdown markup, whitespace collapsed (line wraps differ between the three). */
    private static String plain(String text) {
        return text.replaceAll("<[^>]+>", " ").replace("&#39;", "'").replace("`", "").replace("*", "")
                .replaceAll("\\s+", " ");
    }

    private void assertNoSecretsLogged(CapturedOutput output) {
        String all = output.getAll();
        // Positive control: the raised loggers wrote (SQL at DEBUG/TRACE and the app at DEBUG).
        assertThat(all).contains("Executing prepared SQL statement").contains("o.s.web.servlet.DispatcherServlet");
        assertThat(all).doesNotContain(PASSWORD).doesNotContain(CONTENT).doesNotContain(REPLY)
                .doesNotContain(PROMPT).doesNotContain("sentinel-email-");
        for (String token : tokens) {
            assertThat(all).doesNotContain(token);
        }
    }
}

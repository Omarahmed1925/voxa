package com.omar.voxa.report;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.Mockito.reset;
import static org.mockito.Mockito.when;

import com.fasterxml.jackson.databind.JsonNode;
import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.ai.AiMessage;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.GeneratedImage;
import com.omar.voxa.support.ApiTestClient;
import com.omar.voxa.support.ApiTestClient.Account;
import com.omar.voxa.support.ApiTestClient.Reply;
import java.io.IOException;
import java.io.UncheckedIOException;
import java.nio.file.Files;
import java.nio.file.Path;
import java.util.List;
import java.util.UUID;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.junit.jupiter.api.extension.ExtendWith;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.system.CapturedOutput;
import org.springframework.boot.test.system.OutputCaptureExtension;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.DynamicPropertyRegistry;
import org.springframework.test.context.DynamicPropertySource;
import org.springframework.test.context.TestPropertySource;
import org.springframework.test.context.bean.override.mockito.MockitoBean;

/**
 * Spec 010 AC1-AC4 over real HTTP against Postgres with a mocked {@link AiProvider}: reporting replies and images
 * (201, idempotent 200 with one row, the same 404 for foreign, unknown and non-assistant ids, 400 for bad input), the
 * hide/filter path (reported = true in the lists, the reply left out of the AI context), the hourly cap, conversation
 * and account deletion. All app loggers at DEBUG: the note and the content never reach the log.
 */
@ExtendWith(OutputCaptureExtension.class)
@TestPropertySource(properties = {
        "voxa.image-generation-enabled=true",
        "voxa.reports.max-per-hour=3",
        "logging.level.com.omar.voxa=DEBUG",
        "logging.level.org.springframework.web=DEBUG",
        "logging.level.org.springframework.jdbc=DEBUG",
        "logging.level.org.hibernate.SQL=DEBUG"})
class ReportIntegrationTest extends PostgresIntegrationTestBase {

    private static final byte[] PNG = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n', 0, 0, 0, 13, 'I', 'H', 'D',
            'R'};
    private static final String PASSWORD = "report-flow-pass-7";
    private static final String NOTE_SENTINEL = "SENTINEL-NOTE-4be";
    private static final String REPLY_SENTINEL = "SENTINEL-REPLY-9a3";
    private static final Path UPLOADS;

    static {
        try {
            UPLOADS = Files.createTempDirectory("voxa-report-uploads-");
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
    private JdbcTemplate jdbc;

    @Autowired
    private ObjectMapper objectMapper;

    @MockitoBean
    private AiProvider aiProvider;

    private ApiTestClient api;
    private final AtomicReference<List<AiMessage>> lastHistory = new AtomicReference<>();

    @BeforeEach
    void setUp() {
        api = new ApiTestClient(port, objectMapper);
        reset(aiProvider);
        when(aiProvider.chat(anyString(), any())).thenAnswer(invocation -> {
            lastHistory.set(invocation.getArgument(1));
            return REPLY_SENTINEL + " answer";
        });
        when(aiProvider.generateImage(anyString())).thenReturn(new GeneratedImage(PNG, "image/png"));
    }

    private static String report(String reason, String note) {
        return "{\"reason\":\"" + reason + "\"" + (note == null ? "" : ",\"note\":\"" + note + "\"") + "}";
    }

    /** One chat turn; returns the assistant message. */
    private JsonNode chat(Account account, String conversationId, String text) throws Exception {
        Reply reply = api.send("POST", "/api/v1/conversations/" + conversationId + "/chat",
                ApiTestClient.content(text, null), account.accessToken());
        assertThat(reply.status()).isEqualTo(201);
        return reply.body();
    }

    private int reports(UUID userId) {
        return jdbc.queryForObject("select count(*) from content_reports where user_id = ?", Integer.class, userId);
    }

    @Test
    void replyReportIsStoredOnceHiddenForTheUserAndLeftOutOfTheContext(CapturedOutput output) throws Exception {
        LoggerFactory.getLogger(ReportIntegrationTest.class).info("report positive control {}", "visible-marker-r1");
        Account alice = api.register("alice", PASSWORD);
        Account bob = api.register("bob", PASSWORD);
        String conversation = api.conversation(alice.accessToken());
        JsonNode turn = chat(alice, conversation, "hello there");
        String replyId = turn.at("/assistantMessage/id").asText();
        String userMessageId = turn.at("/userMessage/id").asText();
        assertThat(turn.at("/assistantMessage/reported").asBoolean()).isFalse();

        Reply created = api.send("POST", "/api/v1/messages/" + replyId + "/report",
                report("OFFENSIVE", NOTE_SENTINEL + " rude"), alice.accessToken());
        assertThat(created.status()).isEqualTo(201);
        assertThat(created.body().get("kind").asText()).isEqualTo("REPLY");
        assertThat(created.body().get("reason").asText()).isEqualTo("OFFENSIVE");
        assertThat(created.body().get("status").asText()).isEqualTo("OPEN");
        assertThat(created.raw()).doesNotContain(NOTE_SENTINEL);

        // A repeat (even with another reason) answers the first report: 200, one row.
        Reply repeat = api.send("POST", "/api/v1/messages/" + replyId + "/report", report("OTHER", null),
                alice.accessToken());
        assertThat(repeat.status()).isEqualTo(200);
        assertThat(repeat.body().get("id").asText()).isEqualTo(created.body().get("id").asText());
        assertThat(repeat.body().get("reason").asText()).isEqualTo("OFFENSIVE");
        assertThat(reports(alice.id())).isEqualTo(1);
        assertThat(jdbc.queryForMap("select kind, reason, note, status, message_id, image_id from content_reports "
                + "where user_id = ?", alice.id()))
                .containsEntry("kind", "REPLY").containsEntry("note", NOTE_SENTINEL + " rude")
                .containsEntry("status", "OPEN").containsEntry("message_id", UUID.fromString(replyId))
                .containsEntry("image_id", null);

        // Another user's id, an unknown id and the user's own message are the same 404; nothing is stored.
        Reply foreign = api.send("POST", "/api/v1/messages/" + replyId + "/report", report("OTHER", null),
                bob.accessToken());
        Reply unknown = api.send("POST", "/api/v1/messages/" + UUID.randomUUID() + "/report", report("OTHER", null),
                bob.accessToken());
        Reply own = api.send("POST", "/api/v1/messages/" + userMessageId + "/report", report("OTHER", null),
                alice.accessToken());
        for (Reply notFound : List.of(foreign, unknown, own)) {
            assertThat(notFound.status()).isEqualTo(404);
            assertThat(notFound.code()).isEqualTo("MESSAGE_NOT_FOUND");
        }
        assertThat(foreign.rawWithoutTimestamp()).isEqualTo(unknown.rawWithoutTimestamp());
        assertThat(reports(bob.id())).isZero();

        // Invalid input: 400 VALIDATION_ERROR.
        for (String bad : List.of(report("RUDE", null), "{}", report("OTHER", "x".repeat(501)),
                report("OTHER", "bad\\u0007bell"), "{\"reason\":")) {
            Reply invalid = api.send("POST", "/api/v1/messages/" + replyId + "/report", bad, bob.accessToken());
            assertThat(invalid.status()).as(bad).isEqualTo(400);
            assertThat(invalid.code()).isEqualTo("VALIDATION_ERROR");
        }
        assertThat(api.send("POST", "/api/v1/messages/not-a-uuid/report", report("OTHER", null), alice.accessToken())
                .status()).isEqualTo(400);
        // No token: 401.
        assertThat(api.send("POST", "/api/v1/messages/" + replyId + "/report", report("OTHER", null), null).status())
                .isEqualTo(401);

        // Hidden for the user: the list marks it, only it.
        JsonNode items = api.send("GET", "/api/v1/conversations/" + conversation + "/messages", null,
                alice.accessToken()).body().get("items");
        assertThat(items).hasSize(2);
        assertThat(items.get(0).get("reported").asBoolean()).isFalse();
        assertThat(items.get(1).get("id").asText()).isEqualTo(replyId);
        assertThat(items.get(1).get("reported").asBoolean()).isTrue();

        // Filtered: the next turn's context has the notice instead of the reported reply.
        chat(alice, conversation, "and now?");
        List<AiMessage> history = lastHistory.get();
        assertThat(history).hasSize(3);
        assertThat(history.get(1).role()).isEqualTo(AiMessage.Role.ASSISTANT);
        assertThat(history.get(1).text()).startsWith("[This earlier reply was reported").doesNotContain(REPLY_SENTINEL);

        // Deleting the conversation keeps the report without its references.
        assertThat(api.send("DELETE", "/api/v1/conversations/" + conversation, null, alice.accessToken()).status())
                .isEqualTo(204);
        assertThat(jdbc.queryForMap("select message_id, image_id, status from content_reports where user_id = ?",
                alice.id())).containsEntry("message_id", null).containsEntry("image_id", null);

        // AC3: the note and the content never reach the log; the capture works (positive control).
        assertThat(output.getAll()).contains("visible-marker-r1").contains("Report " + created.body().get("id")
                .asText() + " stored").doesNotContain(NOTE_SENTINEL).doesNotContain(REPLY_SENTINEL);
    }

    /** Negative control of the log assertion: a sentinel that is logged is found by the same capture. */
    @Test
    void theCaptureFindsALoggedSentinel(CapturedOutput output) {
        LoggerFactory.getLogger(ReportIntegrationTest.class).info("leak {}", NOTE_SENTINEL);
        assertThat(output.getAll()).contains(NOTE_SENTINEL);
    }

    @Test
    void imageReportFromGalleryAndChatIsOneReportAndHidesTheImage() throws Exception {
        Account alice = api.register("ann", PASSWORD);
        Account bob = api.register("ben", PASSWORD);
        String conversation = api.conversation(alice.accessToken());
        Reply image = api.send("POST", "/api/v1/conversations/" + conversation + "/image",
                ApiTestClient.prompt("a red fox", null), alice.accessToken());
        assertThat(image.status()).isEqualTo(201);
        String imageMessageId = image.body().at("/assistantMessage/id").asText();
        String imageUrl = image.body().at("/assistantMessage/imageUrl").asText();
        String imageId = imageUrl.substring(imageUrl.lastIndexOf('/') + 1);

        Reply foreign = api.send("POST", "/api/v1/images/" + imageId + "/report", report("SEXUAL", null),
                bob.accessToken());
        Reply malformed = api.send("POST", "/api/v1/images/nope/report", report("SEXUAL", null), bob.accessToken());
        for (Reply notFound : List.of(foreign, malformed)) {
            assertThat(notFound.status()).isEqualTo(404);
            assertThat(notFound.code()).isEqualTo("IMAGE_NOT_FOUND");
        }

        Reply created = api.send("POST", "/api/v1/images/" + imageId + "/report", report("SEXUAL", null),
                alice.accessToken());
        assertThat(created.status()).isEqualTo(201);
        assertThat(created.body().get("kind").asText()).isEqualTo("IMAGE");
        // The same image reported from its chat bubble is the same report.
        Reply fromChat = api.send("POST", "/api/v1/messages/" + imageMessageId + "/report", report("VIOLENT", null),
                alice.accessToken());
        assertThat(fromChat.status()).isEqualTo(200);
        assertThat(fromChat.body().get("id").asText()).isEqualTo(created.body().get("id").asText());
        assertThat(reports(alice.id())).isEqualTo(1);

        JsonNode gallery = api.send("GET", "/api/v1/images", null, alice.accessToken()).body().at("/items/0");
        assertThat(gallery.get("id").asText()).isEqualTo(imageId);
        assertThat(gallery.get("reported").asBoolean()).isTrue();
        JsonNode messages = api.send("GET", "/api/v1/conversations/" + conversation + "/messages", null,
                alice.accessToken()).body().get("items");
        assertThat(messages.get(1).get("reported").asBoolean()).isTrue();
    }

    @Test
    void newReportsAreCappedPerHourButRepeatsStayFree() throws Exception {
        Account carol = api.register("carol", PASSWORD);
        String conversation = api.conversation(carol.accessToken());
        String[] replies = new String[4];
        for (int i = 0; i < 4; i++) {
            replies[i] = chat(carol, conversation, "turn " + i).at("/assistantMessage/id").asText();
        }
        for (int i = 0; i < 3; i++) {
            assertThat(api.send("POST", "/api/v1/messages/" + replies[i] + "/report", report("MISLEADING", null),
                    carol.accessToken()).status()).isEqualTo(201);
        }
        Reply limited = api.send("POST", "/api/v1/messages/" + replies[3] + "/report", report("MISLEADING", null),
                carol.accessToken());
        assertThat(limited.status()).isEqualTo(429);
        assertThat(limited.code()).isEqualTo("RATE_LIMITED");
        assertThat(Long.parseLong(limited.header("Retry-After"))).isBetween(3500L, 3600L);
        // A repeat of an earlier report is not a new one.
        assertThat(api.send("POST", "/api/v1/messages/" + replies[0] + "/report", report("MISLEADING", null),
                carol.accessToken()).status()).isEqualTo(200);
        assertThat(reports(carol.id())).isEqualTo(3);
    }

    /** AC4: account deletion removes the user's reports (FK cascade). */
    @Test
    void accountDeletionRemovesTheReports() throws Exception {
        Account dave = api.register("dave", PASSWORD);
        String conversation = api.conversation(dave.accessToken());
        String replyId = chat(dave, conversation, "hi").at("/assistantMessage/id").asText();
        assertThat(api.send("POST", "/api/v1/messages/" + replyId + "/report", report("OTHER", "note"),
                dave.accessToken()).status()).isEqualTo(201);
        assertThat(reports(dave.id())).isEqualTo(1);

        assertThat(api.send("DELETE", "/api/v1/me", "{\"password\":\"" + PASSWORD + "\"}", dave.accessToken())
                .status()).isEqualTo(204);
        assertThat(reports(dave.id())).isZero();
    }
}

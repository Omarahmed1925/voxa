package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.omar.voxa.ai.AiMessage;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.AiProviderBusyException;
import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.common.error.InvalidCursorException;
import com.omar.voxa.conversation.Conversation;
import com.omar.voxa.conversation.ConversationRepository;
import com.omar.voxa.conversation.ConversationRules;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.ArrayList;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.springframework.data.domain.Pageable;
import org.springframework.transaction.TransactionDefinition;
import org.springframework.transaction.support.AbstractPlatformTransactionManager;
import org.springframework.transaction.support.DefaultTransactionStatus;

class ChatServiceTest {

    private static final UUID USER = UUID.randomUUID();
    private static final UUID CONVERSATION = UUID.randomUUID();
    private static final Instant T = Instant.parse("2026-12-07T10:00:00Z");

    /** Tracks whether a transaction is open, to prove the provider runs outside one. */
    static final class TrackingTxManager extends AbstractPlatformTransactionManager {
        boolean active;
        int commits;

        @Override
        protected Object doGetTransaction() {
            return new Object();
        }

        @Override
        protected void doBegin(Object transaction, TransactionDefinition definition) {
            active = true;
        }

        @Override
        protected void doCommit(DefaultTransactionStatus status) {
            active = false;
            commits++;
        }

        @Override
        protected void doRollback(DefaultTransactionStatus status) {
            active = false;
        }
    }

    private final ConversationRepository conversations = mock(ConversationRepository.class);
    private final MessageRepository messages = mock(MessageRepository.class);
    private final AiProvider ai = mock(AiProvider.class);
    private final TrackingTxManager tx = new TrackingTxManager();
    private ChatService service;

    @BeforeEach
    void setUp() {
        service = new ChatService(conversations, messages, ai, com.omar.voxa.support.UsageFakes.allowing(),
                com.omar.voxa.support.UsageFakes.inFlight(), mock(com.omar.voxa.report.ReportedContent.class),
                Clock.fixed(T, ZoneOffset.UTC), tx);
        Conversation conversation = new Conversation(USER, ConversationRules.DEFAULT_TITLE, T);
        when(conversations.findByIdAndUserId(CONVERSATION, USER)).thenReturn(Optional.of(conversation));
        when(conversations.touchAndAutoTitle(eq(CONVERSATION), eq(USER), any(), anyString(), anyString()))
                .thenReturn(1);
        when(messages.save(any(Message.class))).thenAnswer(invocation -> invocation.getArgument(0));
        when(messages.findLatest(eq(CONVERSATION), any(Pageable.class))).thenReturn(List.of());
    }

    private static Message stored(MessageRole role, String text, int minute) {
        return new Message(CONVERSATION, role, text, T.plusSeconds(60L * minute));
    }

    @Test
    void providerRunsOutsideAnyTransactionAndBothMessagesAreStored() {
        when(ai.chat(anyString(), any())).thenAnswer(invocation -> {
            assertThat(tx.active).as("no transaction during the provider call").isFalse();
            return "Hi there";
        });

        var response = service.chat(USER, CONVERSATION, "Hello");

        assertThat(response.userMessage().content()).isEqualTo("Hello");
        assertThat(response.userMessage().role()).isEqualTo(MessageRole.USER);
        assertThat(response.assistantMessage().content()).isEqualTo("Hi there");
        assertThat(response.assistantMessage().createdAt()).isAfter(response.userMessage().createdAt());
        verify(messages, org.mockito.Mockito.times(2)).save(any(Message.class));
        verify(conversations).touchAndAutoTitle(eq(CONVERSATION), eq(USER), any(), eq("New chat"), eq("Hello"));
    }

    @Test
    void providerFailureWritesNothing() {
        when(ai.chat(anyString(), any())).thenThrow(new AiProviderBusyException(null));

        assertThatThrownBy(() -> service.chat(USER, CONVERSATION, "Hello"))
                .isInstanceOf(AiProviderBusyException.class);

        verify(messages, never()).save(any());
        verify(conversations, never()).touchAndAutoTitle(any(), any(), any(), any(), any());
    }

    @Test
    void foreignConversationIs404BeforeCallingTheProvider() {
        UUID other = UUID.randomUUID();
        when(conversations.findByIdAndUserId(CONVERSATION, other)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.chat(other, CONVERSATION, "Hello"))
                .isInstanceOf(ConversationNotFoundException.class);
        verify(ai, never()).chat(any(), any());
    }

    @Test
    void conversationDeletedDuringProviderCallIs404() {
        when(ai.chat(anyString(), any())).thenReturn("reply");
        when(conversations.touchAndAutoTitle(any(), any(), any(), any(), any())).thenReturn(0);

        assertThatThrownBy(() -> service.chat(USER, CONVERSATION, "Hello"))
                .isInstanceOf(ConversationNotFoundException.class);
        verify(messages, never()).save(any());
    }

    @Test
    void completedClientMessageIdIsReplayedWithoutCallingTheProvider() {
        UUID clientId = UUID.randomUUID();
        Message user = stored(MessageRole.USER, "Hello", 1);
        Message assistant = stored(MessageRole.ASSISTANT, "Stored", 2);
        when(messages.findByConversationIdAndClientMessageId(CONVERSATION, clientId)).thenReturn(Optional.of(user));
        when(messages.findNextByRole(eq(CONVERSATION), eq(MessageRole.ASSISTANT), any(), any(), any()))
                .thenReturn(List.of(assistant));

        var response = service.chat(USER, CONVERSATION, "Hello", clientId);

        assertThat(response.assistantMessage().content()).isEqualTo("Stored");
        verify(ai, never()).chat(any(), any());
        verify(messages, never()).save(any());
    }

    @Test
    void aConcurrentDuplicateSendIsAnsweredWithTheStoredTurn() {
        UUID clientId = UUID.randomUUID();
        when(ai.chat(anyString(), any())).thenReturn("Mine");
        // Not stored when this send starts; the other send commits first and this flush hits the unique index.
        Message user = stored(MessageRole.USER, "Hello", 1);
        when(messages.findByConversationIdAndClientMessageId(CONVERSATION, clientId))
                .thenReturn(Optional.empty(), Optional.of(user));
        when(messages.findNextByRole(eq(CONVERSATION), eq(MessageRole.ASSISTANT), any(), any(), any()))
                .thenReturn(List.of(stored(MessageRole.ASSISTANT, "Theirs", 2)));
        org.mockito.Mockito.doThrow(new org.springframework.dao.DataIntegrityViolationException("dup"))
                .when(messages).flush();

        var response = service.chat(USER, CONVERSATION, "Hello", clientId);

        assertThat(response.assistantMessage().content()).isEqualTo("Theirs");
    }

    @Test
    void contextWindowIsAtMost20ChronologicalStartingWithUser() {
        List<Message> newestFirst = new ArrayList<>();
        for (int i = 30; i >= 1; i--) {
            newestFirst.add(stored(i % 2 == 1 ? MessageRole.USER : MessageRole.ASSISTANT, "m" + i, i));
        }
        List<AiMessage> window = ChatService.contextWindow(newestFirst.subList(0, 19), "new");

        assertThat(window).hasSizeLessThanOrEqualTo(20);
        assertThat(window.get(0).role()).isEqualTo(AiMessage.Role.USER);
        assertThat(window.get(window.size() - 1).text()).isEqualTo("new");
        // m12 (assistant) is the oldest fetched and dropped as a leading assistant message: m13 .. m30, new.
        assertThat(window.get(0).text()).isEqualTo("m13");
        assertThat(window).hasSize(19);
    }

    @Test
    void contextWindowSendsAnImageMessageAsItsPromptNeverItsBytes() {
        List<Message> newestFirst = List.of(
                Message.image(CONVERSATION, "a red fox", "/api/v1/images/" + UUID.randomUUID(), T.plusSeconds(120)),
                stored(MessageRole.USER, "a red fox", 1));
        List<AiMessage> window = ChatService.contextWindow(newestFirst, "make it blue");

        assertThat(window).extracting(AiMessage::text)
                .containsExactly("a red fox", "[image: a red fox]", "make it blue");
        assertThat(window.get(1).role()).isEqualTo(AiMessage.Role.ASSISTANT);
        assertThat(window).noneMatch(message -> message.text().contains("/api/v1/images/"));
    }

    @Test
    void contextWindowCapsAt20() {
        List<Message> newestFirst = new ArrayList<>();
        for (int i = 25; i >= 1; i--) {
            newestFirst.add(stored(MessageRole.USER, "m" + i, i));
        }
        List<AiMessage> window = ChatService.contextWindow(newestFirst, "new");

        assertThat(window).hasSize(20);
        assertThat(window.get(0).text()).isEqualTo("m7");
    }

    @Test
    void serviceAsksForThe19LatestMessages() {
        when(ai.chat(anyString(), any())).thenReturn("ok");
        service.chat(USER, CONVERSATION, "Hello");
        verify(messages).findLatest(eq(CONVERSATION), eq(org.springframework.data.domain.PageRequest.of(0, 19)));
    }

    @Test
    void autoTitleCollapsesWhitespaceRemovesControlsAndTruncatesTo100CodePoints() {
        assertThat(ChatService.autoTitle("  Plan\n\ta   trip\u0007 ")).isEqualTo("Plan a trip");
        String emoji = "\uD83D\uDE00".repeat(150);
        String title = ChatService.autoTitle(emoji);
        assertThat(title.codePointCount(0, title.length())).isEqualTo(100);
    }

    @Test
    void unknownCursorIs400() {
        UUID before = UUID.randomUUID();
        when(messages.findByIdAndConversationId(before, CONVERSATION)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.messages(USER, CONVERSATION, before, 30))
                .isInstanceOf(InvalidCursorException.class);
    }

    @Test
    void autoTitleStripsBidiOverridesZeroWidthAndTagCharacters() {
        // U+202E right-to-left override, U+200B zero-width space, U+FEFF BOM, U+2066/U+2069 isolates,
        // U+E0041 tag character (invisible "ASCII smuggling").
        assertThat(ChatService.autoTitle("\u202Eabc\u200B def\uFEFF\u2066x\u2069\uDB40\uDC41"))
                .isEqualTo("abc defx");
        assertThat(ChatService.autoTitle("\u202E\u200B")).isEqualTo("New chat");
    }

    @Test
    void autoTitleKeepsZwjAndZwnj() {
        String family = "\uD83D\uDC69\u200D\uD83D\uDC67"; // woman ZWJ girl
        String persian = "\u0645\u06CC\u200C\u062E\u0648\u0627\u0647\u0645"; // ZWNJ inside a word
        assertThat(ChatService.autoTitle(family + " " + persian)).isEqualTo(family + " " + persian);
    }

    @Test
    void pageIsChronologicalWithHasMore() {
        List<Message> newestFirst = List.of(stored(MessageRole.ASSISTANT, "c", 3), stored(MessageRole.USER, "b", 2),
                stored(MessageRole.USER, "a", 1));
        when(messages.findLatest(eq(CONVERSATION), any(Pageable.class))).thenReturn(newestFirst);

        var page = service.messages(USER, CONVERSATION, null, 2);

        assertThat(page.hasMore()).isTrue();
        assertThat(page.items()).extracting("content").containsExactly("b", "c");
    }
}

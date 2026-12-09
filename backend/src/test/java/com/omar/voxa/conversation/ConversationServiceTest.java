package com.omar.voxa.conversation;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.when;

import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.common.error.ErrorCode;
import com.omar.voxa.conversation.dto.ConversationPageResponse;
import com.omar.voxa.conversation.dto.ConversationResponse;
import java.time.Clock;
import java.time.Instant;
import java.time.ZoneOffset;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.junit.jupiter.api.BeforeEach;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.SliceImpl;
import org.springframework.test.util.ReflectionTestUtils;

class ConversationServiceTest {

    private static final Instant CREATED = Instant.parse("2026-12-05T10:00:00Z");
    private static final Instant NOW = Instant.parse("2026-12-06T21:30:00.123456789Z");
    private static final Instant NOW_MICROS = Instant.parse("2026-12-06T21:30:00.123456Z");
    private static final UUID OWNER = UUID.fromString("0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11");
    private static final UUID OTHER_USER = UUID.fromString("1c7a8d4f-6e1b-4d2f-8b63-4a1a4c0f3b22");
    private static final UUID CONVERSATION_ID = UUID.fromString("6a1f0c4e-2b7d-4f3a-9c55-0e8d1b2a3c4d");

    private ConversationRepository repository;
    private ConversationService service;

    @BeforeEach
    void setUp() {
        repository = mock(ConversationRepository.class);
        service = new ConversationService(repository, Clock.fixed(NOW, ZoneOffset.UTC), event -> { });
        when(repository.save(any(Conversation.class))).thenAnswer(invocation -> withId(invocation.getArgument(0)));
        when(repository.saveAndFlush(any(Conversation.class))).thenAnswer(invocation -> invocation.getArgument(0));
    }

    private static Conversation withId(Conversation conversation) {
        ReflectionTestUtils.setField(conversation, "id", CONVERSATION_ID);
        return conversation;
    }

    private static Conversation stored(UUID owner, String title) {
        return withId(new Conversation(owner, title, CREATED));
    }

    @Test
    void createWithoutTitleUsesTheDefaultAndTheOwnerFromTheToken() {
        ConversationResponse created = service.create(OWNER, null);

        ArgumentCaptor<Conversation> saved = ArgumentCaptor.forClass(Conversation.class);
        verify(repository).save(saved.capture());
        assertThat(saved.getValue().getUserId()).isEqualTo(OWNER);
        assertThat(created.title()).isEqualTo("New chat");
        assertThat(created.id()).isEqualTo(CONVERSATION_ID);
        // Truncated to the microseconds Postgres stores, so the response equals what is read back later.
        assertThat(created.createdAt()).isEqualTo(NOW_MICROS);
        assertThat(created.updatedAt()).isEqualTo(NOW_MICROS);
    }

    @Test
    void createKeepsAGivenTitle() {
        assertThat(service.create(OWNER, "Trip ideas").title()).isEqualTo("Trip ideas");
    }

    @Test
    void renameChangesTheTitleAndBumpsUpdatedAtOnly() {
        when(repository.findByIdAndUserId(CONVERSATION_ID, OWNER)).thenReturn(Optional.of(stored(OWNER, "Old")));

        ConversationResponse renamed = service.rename(OWNER, CONVERSATION_ID, "New title");

        assertThat(renamed.title()).isEqualTo("New title");
        assertThat(renamed.createdAt()).isEqualTo(CREATED);
        assertThat(renamed.updatedAt()).isEqualTo(NOW_MICROS);
    }

    @Test
    void renameOfAnotherUsersConversationIsNotFound() {
        // The lookup is owner-scoped, so a foreign id is simply absent: same as a random id.
        when(repository.findByIdAndUserId(CONVERSATION_ID, OTHER_USER)).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.rename(OTHER_USER, CONVERSATION_ID, "Mine now"))
                .isInstanceOf(ConversationNotFoundException.class)
                .extracting(e -> ((ConversationNotFoundException) e).errorCode())
                .isEqualTo(ErrorCode.CONVERSATION_NOT_FOUND);
        verify(repository, never()).saveAndFlush(any());
    }

    @Test
    void notFoundCarriesNeitherIdNorTitle() {
        when(repository.findByIdAndUserId(any(), any())).thenReturn(Optional.empty());

        assertThatThrownBy(() -> service.rename(OWNER, CONVERSATION_ID, "SENTINEL-TITLE-9f3"))
                .hasMessage("CONVERSATION_NOT_FOUND")
                .hasMessageNotContaining(CONVERSATION_ID.toString());
    }

    @Test
    void deleteIsOwnerScopedAndZeroRowsIsNotFound() {
        when(repository.deleteByIdAndUserId(CONVERSATION_ID, OWNER)).thenReturn(1);
        when(repository.deleteByIdAndUserId(CONVERSATION_ID, OTHER_USER)).thenReturn(0);

        service.delete(OWNER, CONVERSATION_ID);
        assertThatThrownBy(() -> service.delete(OTHER_USER, CONVERSATION_ID))
                .isInstanceOf(ConversationNotFoundException.class);
    }

    @Test
    void listQueriesTheCallersRowsAndReportsHasNext() {
        when(repository.findPageByUserId(any(), any())).thenReturn(
                new SliceImpl<>(List.of(stored(OWNER, "A")), PageRequest.of(2, 1), true));

        ConversationPageResponse page = service.list(OWNER, 2, 1);

        ArgumentCaptor<Pageable> pageable = ArgumentCaptor.forClass(Pageable.class);
        verify(repository).findPageByUserId(org.mockito.ArgumentMatchers.eq(OWNER), pageable.capture());
        assertThat(pageable.getValue().getPageNumber()).isEqualTo(2);
        assertThat(pageable.getValue().getPageSize()).isEqualTo(1);
        assertThat(page.items()).extracting(ConversationResponse::title).containsExactly("A");
        assertThat(page.page()).isEqualTo(2);
        assertThat(page.size()).isEqualTo(1);
        assertThat(page.hasNext()).isTrue();
    }

    @Test
    void toStringsNeverContainTheTitle() {
        Conversation conversation = stored(OWNER, "SENTINEL-TITLE-9f3");
        assertThat(conversation.toString()).doesNotContain("SENTINEL");
        assertThat(ConversationResponse.from(conversation).toString()).doesNotContain("SENTINEL");
        assertThat(new com.omar.voxa.conversation.dto.RenameConversationRequest("SENTINEL-TITLE-9f3").toString())
                .doesNotContain("SENTINEL");
        assertThat(new com.omar.voxa.conversation.dto.CreateConversationRequest("SENTINEL-TITLE-9f3").toString())
                .doesNotContain("SENTINEL");
    }
}

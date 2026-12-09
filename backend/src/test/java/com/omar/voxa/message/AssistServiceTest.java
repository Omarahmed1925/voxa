package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.doThrow;
import static org.mockito.Mockito.inOrder;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.never;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import com.omar.voxa.ai.AiMessage;
import com.omar.voxa.ai.AiProviderBusyException;
import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.config.FeatureFlags;
import com.omar.voxa.common.error.DailyLimitReachedException;
import com.omar.voxa.message.dto.ChatResponse;
import com.omar.voxa.support.UsageFakes;
import com.omar.voxa.usage.InFlightLimits;
import com.omar.voxa.usage.UsageService;
import java.time.Instant;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.mockito.InOrder;

/** Spec 007 AC10-AC14: routing only; the paths themselves are tested in their own classes and end to end. */
class AssistServiceTest {

    private static final UUID USER = UUID.randomUUID();
    private static final UUID CONVERSATION = UUID.randomUUID();
    private static final List<AiMessage> HISTORY = List.of(new AiMessage(AiMessage.Role.USER, "x"));

    private final ChatService chat = mock(ChatService.class);
    private final ChatStreamService stream = mock(ChatStreamService.class);
    private final ImageTurnService images = mock(ImageTurnService.class);
    private final IntentClassifier classifier = mock(IntentClassifier.class);
    private final ChatResponse textAnswer = new ChatResponse(null, null, null);
    private final ChatResponse imageAnswer = new ChatResponse(null, null, null);
    private final UsageService usage = mock(UsageService.class);
    /** A real ticket (slot + unit over a stub repository): the routing under test only passes it on. */
    private final ImageTurnService.Ticket ticket = new ImageTurnService(chat, null, null, null, null,
            new FeatureFlags(true), UsageFakes.allowing(), UsageFakes.inFlight()).begin(USER);

    private AssistService service(boolean enabled) {
        when(images.begin(USER)).thenReturn(ticket);
        if (chat.acquireReply(USER) == null) {
            when(chat.acquireReply(any())).thenAnswer(inv -> UsageFakes.inFlight().acquireReply(USER));
        }
        return new AssistService(new FeatureFlags(enabled), chat, stream, images, classifier, usage);
    }

    @Test
    void flagOffIsChatWithoutAnyClassification() {
        when(chat.chat(USER, CONVERSATION, "draw a cat", null)).thenReturn(textAnswer);

        assertThat(service(false).assist(USER, CONVERSATION, "draw a cat", null)).isSameAs(textAnswer);

        verifyNoInteractions(classifier, images);
    }

    @Test
    void flagOffStreamIsTheChatStreamWithoutAnyClassification() {
        service(false).assistStream(USER, CONVERSATION, "draw a cat", null);

        verify(stream).stream(USER, CONVERSATION, "draw a cat", null);
        verifyNoInteractions(classifier, images);
    }

    @Test
    void flagOnLooksUpTheConversationBeforeClassifyingAndRoutesImage() {
        when(chat.prepare(USER, CONVERSATION, "draw a cat", null)).thenReturn(new ChatService.Turn(HISTORY, null));
        when(classifier.classify("draw a cat")).thenReturn(Intent.IMAGE);
        AssistService service = service(true);
        when(images.complete(ticket, USER, CONVERSATION, "draw a cat", null)).thenReturn(imageAnswer);

        assertThat(service.assist(USER, CONVERSATION, "draw a cat", null)).isSameAs(imageAnswer);

        // The classification is free; the image slot and unit are taken only for an IMAGE decision.
        InOrder order = inOrder(chat, classifier, images);
        order.verify(chat).prepare(USER, CONVERSATION, "draw a cat", null);
        order.verify(classifier).classify("draw a cat");
        order.verify(images).begin(USER);
        order.verify(images).complete(ticket, USER, CONVERSATION, "draw a cat", null);
        verify(chat, never()).answer(any(), any(), anyString(), any(), any());
    }

    @Test
    void flagOnTextUsesThePreparedTurnOfTheChatPath() {
        ChatService.Turn turn = new ChatService.Turn(HISTORY, null);
        when(chat.prepare(USER, CONVERSATION, "hi", null)).thenReturn(turn);
        when(classifier.classify("hi")).thenReturn(Intent.TEXT);
        when(chat.answer(USER, CONVERSATION, "hi", null, turn)).thenReturn(textAnswer);

        assertThat(service(true).assist(USER, CONVERSATION, "hi", null)).isSameAs(textAnswer);
        verifyNoInteractions(images);
    }

    @Test
    void unknownConversationIs404BeforeAnyClassification() {
        when(chat.prepare(any(), any(), anyString(), any())).thenThrow(new ConversationNotFoundException());

        assertThatThrownBy(() -> service(true).assist(USER, CONVERSATION, "draw", null))
                .isInstanceOf(ConversationNotFoundException.class);
        verifyNoInteractions(classifier, images);
    }

    @Test
    void replayedSendIsReturnedWithoutClassifying() {
        when(chat.prepare(USER, CONVERSATION, "draw", null)).thenReturn(new ChatService.Turn(null, imageAnswer));

        assertThat(service(true).assist(USER, CONVERSATION, "draw", null)).isSameAs(imageAnswer);
        verifyNoInteractions(classifier, images);
    }

    @Test
    void anImageFailureAfterAnImageDecisionFailsTheRequestNeverFallsBackToText() {
        when(chat.prepare(USER, CONVERSATION, "draw", null)).thenReturn(new ChatService.Turn(HISTORY, null));
        when(classifier.classify("draw")).thenReturn(Intent.IMAGE);
        AssistService service = service(true);
        when(images.complete(ticket, USER, CONVERSATION, "draw", null))
                .thenThrow(new AiProviderErrorException("finish_image_safety"))
                .thenThrow(new AiProviderBusyException(null));

        assertThatThrownBy(() -> service.assist(USER, CONVERSATION, "draw", null))
                .isInstanceOf(AiProviderErrorException.class);
        assertThatThrownBy(() -> service.assist(USER, CONVERSATION, "draw", null))
                .isInstanceOf(AiProviderBusyException.class);

        // Over the image limit: 429 (kind IMAGE), never a text answer.
        when(images.begin(USER)).thenThrow(new DailyLimitReachedException("IMAGE", Instant.EPOCH,
                Instant.EPOCH.plusSeconds(60)));
        assertThatThrownBy(() -> service.assist(USER, CONVERSATION, "draw", null))
                .isInstanceOf(DailyLimitReachedException.class);
        verify(chat, never()).answer(any(), any(), anyString(), any(), any());
        verify(chat, never()).chat(any(), any(), anyString(), any());
    }

    @Test
    void flagOnStreamUsesTheProducerVariant() {
        service(true).assistStream(USER, CONVERSATION, "hi", null);

        verify(stream).stream(eq(USER), eq(CONVERSATION), eq("hi"), eq(null), any(ChatStreamService.Producer.class),
                any(ChatStreamService.Preflight.class));
        verify(stream, never()).stream(USER, CONVERSATION, "hi", null);
    }

    private ChatStreamService.Producer producer() {
        service(true).assistStream(USER, CONVERSATION, "draw a cat", null);
        ArgumentCaptor<ChatStreamService.Producer> captor = ArgumentCaptor.forClass(ChatStreamService.Producer.class);
        verify(stream).stream(eq(USER), eq(CONVERSATION), eq("draw a cat"), eq(null), captor.capture(), any());
        return captor.getValue();
    }

    private ChatStreamService.Preflight preflight() {
        service(true).assistStream(USER, CONVERSATION, "draw a cat", null);
        ArgumentCaptor<ChatStreamService.Preflight> captor =
                ArgumentCaptor.forClass(ChatStreamService.Preflight.class);
        verify(stream).stream(eq(USER), eq(CONVERSATION), eq("draw a cat"), eq(null), any(), captor.capture());
        return captor.getValue();
    }

    private static final class RecordingSink implements ChatStreamService.Sink {
        final List<String> events = new java.util.ArrayList<>();

        @Override
        public void delta(String text) {
            events.add("delta");
        }

        @Override
        public void event(String name, Object data) {
            events.add(name + ":" + data);
        }

        @Override
        public <T> T paid(java.util.function.Supplier<T> work, Runnable notStarted) {
            events.add("paid");
            return work.get();
        }

        @Override
        public void hold(UsageService.Reservation reservation) {
            events.add("hold");
        }
    }

    @Test
    void streamedTextHoldsAChatUnitBeforeStreaming() {
        when(classifier.classify("draw a cat")).thenReturn(Intent.TEXT);
        RecordingSink sink = new RecordingSink();

        producer().produce(HISTORY, sink);

        verify(stream).reserveChat(USER);
        verify(stream).textReply(USER, CONVERSATION, "draw a cat", null, HISTORY, sink);
        assertThat(sink.events).containsExactly("hold");
        verify(images, never()).begin(any());
    }

    @Test
    void streamedPreflightRefusesOnlyWhenBothKindsAreUsedUp() {
        DailyLimitReachedException bothFull = new DailyLimitReachedException("CHAT", Instant.EPOCH,
                Instant.EPOCH.plusSeconds(60));
        ChatStreamService.Preflight preflight = preflight();

        assertThat(preflight.check()).isNull();
        doThrow(bothFull).when(usage).requireAnyLeft(USER);
        assertThatThrownBy(preflight::check).isSameAs(bothFull);
    }

    @Test
    void bothKindsUsedUpRefusesBeforeTheClassificationAndFreesTheReplySlot() {
        when(chat.prepare(USER, CONVERSATION, "draw a cat", null)).thenReturn(new ChatService.Turn(HISTORY, null));
        InFlightLimits.Slot slot = UsageFakes.inFlight().acquireReply(USER);
        when(chat.acquireReply(USER)).thenReturn(slot);
        DailyLimitReachedException bothFull = new DailyLimitReachedException("CHAT", Instant.EPOCH,
                Instant.EPOCH.plusSeconds(60));
        doThrow(bothFull).when(usage).requireAnyLeft(USER);

        assertThatThrownBy(() -> service(true).assist(USER, CONVERSATION, "draw a cat", null)).isSameAs(bothFull);

        verifyNoInteractions(classifier, images);
        verify(chat, never()).answer(any(), any(), anyString(), any(), any());
        InOrder order = inOrder(chat, usage);
        order.verify(chat).acquireReply(USER);
        order.verify(usage).requireAnyLeft(USER);
    }

    @Test
    void streamedImageIsPendingThenStoredBeforeTheOutcomeIsAskedFor() {
        when(classifier.classify("draw a cat")).thenReturn(Intent.IMAGE);
        ChatStreamService.Producer producer = producer();
        when(images.complete(ticket, USER, CONVERSATION, "draw a cat", null)).thenReturn(imageAnswer);
        RecordingSink sink = new RecordingSink();

        ChatStreamService.Outcome outcome = producer.produce(HISTORY, sink);

        // AC28: generate and store are one paid step (detached from the stream, see ImageStreamDisconnectTest);
        // the session may never call store(). The ticket is taken before the pending event.
        verify(images).complete(ticket, USER, CONVERSATION, "draw a cat", null);
        assertThat(sink.events).containsExactly("pending:" + AssistService.Pending.IMAGE, "paid");
        assertThat(outcome.store().response()).isSameAs(imageAnswer);
        verify(chat, never()).answer(any(), any(), anyString(), any(), any());
    }

    @Test
    void streamedImageForADeletedConversationSurfacesAsNotFoundFromTheOutcome() {
        when(classifier.classify("draw a cat")).thenReturn(Intent.IMAGE);
        ChatStreamService.Producer producer = producer();
        when(images.complete(ticket, USER, CONVERSATION, "draw a cat", null))
                .thenThrow(new ConversationNotFoundException());

        ChatStreamService.Outcome outcome = producer.produce(HISTORY, new RecordingSink());

        assertThatThrownBy(outcome::store).isInstanceOf(ConversationNotFoundException.class);
    }

    @Test
    void streamedImageFailureStoresNothing() {
        when(classifier.classify("draw a cat")).thenReturn(Intent.IMAGE);
        ChatStreamService.Producer producer = producer();
        when(images.complete(ticket, USER, CONVERSATION, "draw a cat", null))
                .thenThrow(new AiProviderErrorException("finish_IMAGE_SAFETY"));

        assertThatThrownBy(() -> producer.produce(HISTORY, new RecordingSink()))
                .isInstanceOf(AiProviderErrorException.class);
        verify(images, never()).store(any(), any(), anyString(), any(), any(), any());
    }

    @Test
    void streamedImageOverTheLimitIsRefusedBeforeThePendingEvent() {
        when(classifier.classify("draw a cat")).thenReturn(Intent.IMAGE);
        ChatStreamService.Producer producer = producer();
        when(images.begin(USER)).thenThrow(new DailyLimitReachedException("IMAGE", Instant.EPOCH,
                Instant.EPOCH.plusSeconds(60)));
        RecordingSink sink = new RecordingSink();

        assertThatThrownBy(() -> producer.produce(HISTORY, sink)).isInstanceOf(DailyLimitReachedException.class);
        assertThat(sink.events).isEmpty();
    }
}

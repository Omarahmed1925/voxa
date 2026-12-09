package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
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
import com.omar.voxa.image.ImageFormat;
import com.omar.voxa.image.ValidatedImage;
import com.omar.voxa.message.dto.ChatResponse;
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

    private AssistService service(boolean enabled) {
        return new AssistService(new FeatureFlags(enabled), chat, stream, images, classifier);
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
        ValidatedImage image = new ValidatedImage(new byte[] {1}, ImageFormat.PNG);
        when(chat.prepare(USER, CONVERSATION, "draw a cat", null)).thenReturn(new ChatService.Turn(HISTORY, null));
        when(classifier.classify("draw a cat")).thenReturn(Intent.IMAGE);
        when(images.generate(CONVERSATION, "draw a cat")).thenReturn(image);
        when(images.store(USER, CONVERSATION, "draw a cat", null, image)).thenReturn(imageAnswer);

        assertThat(service(true).assist(USER, CONVERSATION, "draw a cat", null)).isSameAs(imageAnswer);

        InOrder order = inOrder(chat, classifier, images);
        order.verify(chat).prepare(USER, CONVERSATION, "draw a cat", null);
        order.verify(classifier).classify("draw a cat");
        order.verify(images).generate(CONVERSATION, "draw a cat");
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
        when(images.generate(CONVERSATION, "draw")).thenThrow(new AiProviderErrorException("finish_image_safety"));

        assertThatThrownBy(() -> service(true).assist(USER, CONVERSATION, "draw", null))
                .isInstanceOf(AiProviderErrorException.class);

        org.mockito.Mockito.doThrow(new AiProviderBusyException(null)).when(images).generate(CONVERSATION, "draw");
        assertThatThrownBy(() -> service(true).assist(USER, CONVERSATION, "draw", null))
                .isInstanceOf(AiProviderBusyException.class);
        verify(chat, never()).answer(any(), any(), anyString(), any(), any());
        verify(chat, never()).chat(any(), any(), anyString(), any());
    }

    @Test
    void flagOnStreamUsesTheProducerVariant() {
        service(true).assistStream(USER, CONVERSATION, "hi", null);

        verify(stream).stream(eq(USER), eq(CONVERSATION), eq("hi"), eq(null), any(ChatStreamService.Producer.class));
        verify(stream, never()).stream(USER, CONVERSATION, "hi", null);
    }

    private ChatStreamService.Producer producer() {
        service(true).assistStream(USER, CONVERSATION, "draw a cat", null);
        ArgumentCaptor<ChatStreamService.Producer> captor = ArgumentCaptor.forClass(ChatStreamService.Producer.class);
        verify(stream).stream(eq(USER), eq(CONVERSATION), eq("draw a cat"), eq(null), captor.capture());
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
        public <T> T paid(java.util.function.Supplier<T> work) {
            events.add("paid");
            return work.get();
        }
    }

    @Test
    void streamedImageIsPendingThenStoredBeforeTheOutcomeIsAskedFor() {
        ValidatedImage image = new ValidatedImage(new byte[] {1}, ImageFormat.PNG);
        when(classifier.classify("draw a cat")).thenReturn(Intent.IMAGE);
        when(images.generate(CONVERSATION, "draw a cat")).thenReturn(image);
        when(images.store(USER, CONVERSATION, "draw a cat", null, image)).thenReturn(imageAnswer);
        RecordingSink sink = new RecordingSink();

        ChatStreamService.Outcome outcome = producer().produce(HISTORY, sink);

        // AC28: generate and store are one paid step (detached from the stream, see ImageStreamDisconnectTest);
        // the session may never call store().
        verify(images).store(USER, CONVERSATION, "draw a cat", null, image);
        assertThat(sink.events).containsExactly("pending:" + AssistService.Pending.IMAGE, "paid");
        assertThat(outcome.store()).isSameAs(imageAnswer);
        verify(chat, never()).answer(any(), any(), anyString(), any(), any());
    }

    @Test
    void streamedImageForADeletedConversationSurfacesAsNotFoundFromTheOutcome() {
        ValidatedImage image = new ValidatedImage(new byte[] {1}, ImageFormat.PNG);
        when(classifier.classify("draw a cat")).thenReturn(Intent.IMAGE);
        when(images.generate(CONVERSATION, "draw a cat")).thenReturn(image);
        when(images.store(USER, CONVERSATION, "draw a cat", null, image))
                .thenThrow(new ConversationNotFoundException());

        ChatStreamService.Outcome outcome = producer().produce(HISTORY, new RecordingSink());

        assertThatThrownBy(outcome::store).isInstanceOf(ConversationNotFoundException.class);
    }

    @Test
    void streamedImageFailureStoresNothing() {
        when(classifier.classify("draw a cat")).thenReturn(Intent.IMAGE);
        when(images.generate(CONVERSATION, "draw a cat")).thenThrow(new AiProviderErrorException("finish_IMAGE_SAFETY"));

        assertThatThrownBy(() -> producer().produce(HISTORY, new RecordingSink()))
                .isInstanceOf(AiProviderErrorException.class);
        verify(images, never()).store(any(), any(), anyString(), any(), any());
    }
}

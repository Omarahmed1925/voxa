package com.omar.voxa.message;

import static org.assertj.core.api.Assertions.assertThat;
import static org.assertj.core.api.Assertions.assertThatThrownBy;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.ArgumentMatchers.anyString;
import static org.mockito.ArgumentMatchers.eq;
import static org.mockito.Mockito.mock;
import static org.mockito.Mockito.verify;
import static org.mockito.Mockito.verifyNoInteractions;
import static org.mockito.Mockito.when;

import com.omar.voxa.ai.AiMessage;
import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.ai.AiProviderErrorException;
import com.omar.voxa.ai.GeneratedImage;
import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.common.error.ImageGenerationDisabledException;
import com.omar.voxa.config.FeatureFlags;
import com.omar.voxa.image.ImageRepository;
import com.omar.voxa.image.ImageValidator;
import com.omar.voxa.storage.StorageProperties;
import com.omar.voxa.storage.StorageService;
import java.nio.file.Path;
import java.util.List;
import java.util.UUID;
import org.junit.jupiter.api.Test;
import org.mockito.ArgumentCaptor;
import org.springframework.dao.DataAccessResourceFailureException;
import org.springframework.util.unit.DataSize;

/** Spec 007 AC1, AC2, AC5: the order of checks and that a failure leaves nothing stored. */
class ImageTurnServiceTest {

    private static final UUID USER = UUID.randomUUID();
    private static final UUID CONVERSATION = UUID.randomUUID();
    private static final byte[] PNG = {(byte) 0x89, 'P', 'N', 'G', '\r', '\n', 0x1A, '\n', 7};

    private final ChatService chat = mock(ChatService.class);
    private final AiProvider ai = mock(AiProvider.class);
    private final StorageService storage = mock(StorageService.class);
    private final ImageRepository repository = mock(ImageRepository.class);
    private final ImageValidator validator = new ImageValidator(new StorageProperties(Path.of("u"),
            DataSize.ofMegabytes(8)));

    private ImageTurnService service(boolean enabled) {
        return new ImageTurnService(chat, ai, validator, storage, repository, new FeatureFlags(enabled),
                com.omar.voxa.support.UsageFakes.allowing(), com.omar.voxa.support.UsageFakes.inFlight());
    }

    private void conversationExists() {
        when(chat.prepare(eq(USER), eq(CONVERSATION), anyString(), any())).thenReturn(
                new ChatService.Turn(List.of(new AiMessage(AiMessage.Role.USER, "p")), null));
    }

    @Test
    void unknownConversationIs404EvenWithTheFlagOff() {
        when(chat.prepare(any(), any(), anyString(), any())).thenThrow(new ConversationNotFoundException());

        assertThatThrownBy(() -> service(false).create(USER, CONVERSATION, "p", null))
                .isInstanceOf(ConversationNotFoundException.class);
        verifyNoInteractions(ai, storage, repository);
    }

    @Test
    void flagOffIs503BeforeAnyAiCallOrWrite() {
        conversationExists();

        assertThatThrownBy(() -> service(false).create(USER, CONVERSATION, "p", null))
                .isInstanceOf(ImageGenerationDisabledException.class);
        verifyNoInteractions(ai, storage, repository);
        verify(chat, org.mockito.Mockito.never()).storeImage(any(), any(), anyString(), any(), anyString(), any());
    }

    @Test
    void anAiFailureOrAnInvalidPayloadStoresNothing() {
        conversationExists();
        when(ai.generateImage("p")).thenThrow(new AiProviderErrorException("finish_image_safety"));
        assertThatThrownBy(() -> service(true).create(USER, CONVERSATION, "p", null))
                .isInstanceOf(AiProviderErrorException.class);

        org.mockito.Mockito.reset(ai);
        when(ai.generateImage("p")).thenReturn(new GeneratedImage("<svg/>".getBytes(), "image/png"));
        assertThatThrownBy(() -> service(true).create(USER, CONVERSATION, "p", null))
                .isInstanceOf(AiProviderErrorException.class);

        verifyNoInteractions(storage, repository);
        verify(chat, org.mockito.Mockito.never()).storeImage(any(), any(), anyString(), any(), anyString(), any());
    }

    @Test
    void storesTheFileUnderAServerKeyThenTheRows() {
        conversationExists();
        when(ai.generateImage("p")).thenReturn(new GeneratedImage(PNG, "image/jpeg"));
        ArgumentCaptor<String> url = ArgumentCaptor.forClass(String.class);
        when(chat.storeImage(eq(USER), eq(CONVERSATION), eq("p"), any(), url.capture(), any())).thenAnswer(
                invocation -> new ChatService.Stored(new com.omar.voxa.message.dto.ChatResponse(null,
                        new com.omar.voxa.message.dto.MessageResponse(UUID.randomUUID(), MessageRole.ASSISTANT,
                                MessageType.IMAGE, "p", invocation.getArgument(4), null, false), null), true));

        service(true).create(USER, CONVERSATION, "p", null);

        ArgumentCaptor<String> key = ArgumentCaptor.forClass(String.class);
        verify(storage).store(key.capture(), eq(PNG));
        // Detected type wins over the claimed image/jpeg.
        assertThat(key.getValue()).matches("[0-9a-f-]{36}\\.png");
        assertThat(url.getValue()).isEqualTo("/api/v1/images/" + key.getValue().replace(".png", ""));
        verify(storage, org.mockito.Mockito.never()).delete(anyString());
    }

    @Test
    void theFileIsRemovedWhenTheRowsAreNotWritten() {
        conversationExists();
        when(ai.generateImage("p")).thenReturn(new GeneratedImage(PNG, "image/png"));
        when(chat.storeImage(any(), any(), anyString(), any(), anyString(), any()))
                .thenThrow(new ConversationNotFoundException())
                .thenThrow(new DataAccessResourceFailureException("db down"));

        assertThatThrownBy(() -> service(true).create(USER, CONVERSATION, "p", null))
                .isInstanceOf(ConversationNotFoundException.class);
        assertThatThrownBy(() -> service(true).create(USER, CONVERSATION, "p", null))
                .isInstanceOf(DataAccessResourceFailureException.class);

        ArgumentCaptor<String> stored = ArgumentCaptor.forClass(String.class);
        verify(storage, org.mockito.Mockito.times(2)).store(stored.capture(), any());
        verify(storage).delete(stored.getAllValues().get(0));
        verify(storage).delete(stored.getAllValues().get(1));
    }
}

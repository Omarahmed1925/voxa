package com.omar.voxa.message;

import com.omar.voxa.ai.AiProvider;
import com.omar.voxa.common.error.ImageGenerationDisabledException;
import com.omar.voxa.config.FeatureFlags;
import com.omar.voxa.image.Image;
import com.omar.voxa.image.ImageRepository;
import com.omar.voxa.image.ImageValidator;
import com.omar.voxa.image.ValidatedImage;
import com.omar.voxa.message.dto.ChatResponse;
import com.omar.voxa.storage.StorageService;
import java.util.Objects;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.stereotype.Service;

/**
 * An image turn (spec 007 AC1-AC2), in the three steps of {@link ChatService#chat}: (1) the owner-scoped lookup and
 * replay check (404 first), then the flag (503 before any AI call or write); (2) the image call outside any
 * transaction, then size and magic-byte validation; (3) the file is written, then one write transaction stores both
 * messages and the {@code images} row. If (2) fails nothing is stored; if (3) fails the file is removed again.
 * Logs carry ids, sizes and durations only: never the prompt or image bytes.
 */
@Service
public class ImageTurnService {

    private static final Logger log = LoggerFactory.getLogger(ImageTurnService.class);

    private final ChatService chatService;
    private final AiProvider aiProvider;
    private final ImageValidator validator;
    private final StorageService storageService;
    private final ImageRepository imageRepository;
    private final FeatureFlags featureFlags;

    public ImageTurnService(ChatService chatService, AiProvider aiProvider, ImageValidator validator,
            StorageService storageService, ImageRepository imageRepository, FeatureFlags featureFlags) {
        this.chatService = chatService;
        this.aiProvider = aiProvider;
        this.validator = validator;
        this.storageService = storageService;
        this.imageRepository = imageRepository;
        this.featureFlags = featureFlags;
    }

    /** {@code POST .../image}. @param prompt already stripped and validated */
    public ChatResponse create(UUID userId, UUID conversationId, String prompt, UUID clientMessageId) {
        ChatService.Turn turn = chatService.prepare(userId, conversationId, prompt, clientMessageId);
        if (turn.replay() != null) {
            return turn.replay();
        }
        if (!featureFlags.imageGenerationEnabled()) {
            throw new ImageGenerationDisabledException();
        }
        return store(userId, conversationId, prompt, clientMessageId, generate(conversationId, prompt));
    }

    /** Step 2: the provider call and validation. No transaction, nothing stored. */
    ValidatedImage generate(UUID conversationId, String prompt) {
        long started = System.nanoTime();
        ValidatedImage image = validator.validate(aiProvider.generateImage(prompt));
        log.info("AI image for conversation {}: {} {} bytes, {} ms", conversationId, image.format(),
                image.bytes().length, (System.nanoTime() - started) / 1_000_000);
        return image;
    }

    /** Step 3: the file, then the rows; the file is removed again when the rows are not written. */
    ChatResponse store(UUID userId, UUID conversationId, String prompt, UUID clientMessageId, ValidatedImage image) {
        UUID imageId = UUID.randomUUID();
        String key = Image.storageKey(imageId, image.format());
        String url = Image.url(imageId);
        storageService.store(key, image.bytes());
        ChatResponse response;
        try {
            response = chatService.storeImage(userId, conversationId, prompt, clientMessageId, url,
                    assistant -> imageRepository.saveAndFlush(new Image(imageId, userId, conversationId,
                            assistant.getId(), image.format(), image.bytes().length, key, assistant.getCreatedAt())));
        } catch (RuntimeException ex) {
            removeQuietly(key, conversationId);
            throw ex;
        }
        if (!Objects.equals(response.assistantMessage().imageUrl(), url)) {
            // A concurrent duplicate send stored its own image first; this file is unused.
            removeQuietly(key, conversationId);
        } else {
            log.info("Image {} stored for conversation {}", imageId, conversationId);
        }
        return response;
    }

    private void removeQuietly(String key, UUID conversationId) {
        try {
            storageService.delete(key);
        } catch (RuntimeException ex) {
            log.warn("Unused image file {} of conversation {} could not be removed: {}", key, conversationId,
                    ex.getClass().getSimpleName());
        }
    }
}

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
import com.omar.voxa.usage.InFlightLimits;
import com.omar.voxa.usage.UsageKind;
import com.omar.voxa.usage.UsageService;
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
 *
 * <p>Stage 8: before step 2 a {@link Ticket} takes the user's image slot (one paid image call at a time, 429
 * IMAGE_IN_PROGRESS) and one image unit (429 DAILY_LIMIT_REACHED). The unit is kept only when step 3 wrote the turn.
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
    private final UsageService usageService;
    private final InFlightLimits inFlightLimits;

    public ImageTurnService(ChatService chatService, AiProvider aiProvider, ImageValidator validator,
            StorageService storageService, ImageRepository imageRepository, FeatureFlags featureFlags,
            UsageService usageService, InFlightLimits inFlightLimits) {
        this.chatService = chatService;
        this.aiProvider = aiProvider;
        this.validator = validator;
        this.storageService = storageService;
        this.imageRepository = imageRepository;
        this.featureFlags = featureFlags;
        this.usageService = usageService;
        this.inFlightLimits = inFlightLimits;
    }

    /**
     * The image slot and the image unit of one paid image call. {@link #close} (idempotent) gives back the unit unless
     * the turn was written and frees the slot; it must run when the call ends, however it ends.
     */
    public final class Ticket implements AutoCloseable {
        private final InFlightLimits.Slot slot;
        private final UsageService.Reservation reservation;

        private Ticket(InFlightLimits.Slot slot, UsageService.Reservation reservation) {
            this.slot = slot;
            this.reservation = reservation;
        }

        @Override
        public void close() {
            try {
                usageService.settle(reservation);
            } finally {
                slot.release();
            }
        }
    }

    /**
     * Takes the slot, then the unit (in this order: the in-flight cap is checked before the quota).
     *
     * @throws com.omar.voxa.common.error.ImageInProgressException    another image call of this user is running
     * @throws com.omar.voxa.common.error.DailyLimitReachedException the daily image limit is used up
     */
    Ticket begin(UUID userId) {
        InFlightLimits.Slot slot = inFlightLimits.acquireImage(userId);
        try {
            return new Ticket(slot, usageService.reserve(userId, UsageKind.IMAGE));
        } catch (RuntimeException ex) {
            slot.release();
            throw ex;
        }
    }

    /** Steps 2 and 3 under {@code ticket}, which is closed at the end whatever happens. */
    ChatResponse complete(Ticket ticket, UUID userId, UUID conversationId, String prompt, UUID clientMessageId) {
        try (ticket) {
            return store(userId, conversationId, prompt, clientMessageId, generate(conversationId, prompt), ticket);
        }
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
        return complete(begin(userId), userId, conversationId, prompt, clientMessageId);
    }

    /** Step 2: the provider call and validation. No transaction, nothing stored. */
    ValidatedImage generate(UUID conversationId, String prompt) {
        long started = System.nanoTime();
        ValidatedImage image = validator.validate(aiProvider.generateImage(prompt));
        log.info("AI image for conversation {}: {} {} bytes, {} ms", conversationId, image.format(),
                image.bytes().length, (System.nanoTime() - started) / 1_000_000);
        return image;
    }

    /**
     * Step 3: the file, then the rows; the file is removed again when the rows are not written. The ticket's unit is
     * kept once the rows step returned (written, or a duplicate twin's turn returned); a deleted conversation or a
     * failed write gives it back.
     */
    ChatResponse store(UUID userId, UUID conversationId, String prompt, UUID clientMessageId, ValidatedImage image,
            Ticket ticket) {
        UUID imageId = UUID.randomUUID();
        String key = Image.storageKey(imageId, image.format());
        String url = Image.url(imageId);
        storageService.store(key, image.bytes());
        ChatService.Stored stored;
        try {
            stored = chatService.storeImage(userId, conversationId, prompt, clientMessageId, url,
                    assistant -> imageRepository.saveAndFlush(new Image(imageId, userId, conversationId,
                            assistant.getId(), image.format(), image.bytes().length, key, assistant.getCreatedAt())));
        } catch (RuntimeException ex) {
            removeQuietly(key, conversationId);
            throw ex;
        }
        // The image was generated: its unit counts, also when a concurrent duplicate send stored its own image first.
        if (ticket != null && ticket.reservation != null) {
            ticket.reservation.keep();
        }
        if (!stored.written()) {
            // That twin's turn is returned; this file is unused.
            removeQuietly(key, conversationId);
        } else {
            log.info("Image {} stored for conversation {}", imageId, conversationId);
        }
        return stored.response();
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

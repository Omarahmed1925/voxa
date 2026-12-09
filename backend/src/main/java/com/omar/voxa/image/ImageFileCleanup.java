package com.omar.voxa.image;

import com.omar.voxa.conversation.ConversationDeletedEvent;
import com.omar.voxa.storage.StorageService;
import java.util.List;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.event.EventListener;
import org.springframework.stereotype.Component;
import org.springframework.transaction.support.TransactionSynchronization;
import org.springframework.transaction.support.TransactionSynchronizationManager;

/**
 * Spec 007 AC9: the {@code images} rows go with the conversation (FK cascade); their files are deleted best effort
 * after the commit. A failed file delete never fails the request and is logged with the key (a UUID) only.
 */
@Component
public class ImageFileCleanup {

    private static final Logger log = LoggerFactory.getLogger(ImageFileCleanup.class);

    private final ImageRepository imageRepository;
    private final StorageService storageService;

    public ImageFileCleanup(ImageRepository imageRepository, StorageService storageService) {
        this.imageRepository = imageRepository;
        this.storageService = storageService;
    }

    @EventListener
    public void onConversationDeleted(ConversationDeletedEvent event) {
        List<String> keys = imageRepository.findStorageKeys(event.conversationId(), event.userId());
        if (keys.isEmpty()) {
            return;
        }
        if (!TransactionSynchronizationManager.isSynchronizationActive()) {
            deleteFiles(keys, event);
            return;
        }
        TransactionSynchronizationManager.registerSynchronization(new TransactionSynchronization() {
            @Override
            public void afterCommit() {
                deleteFiles(keys, event);
            }
        });
    }

    void deleteFiles(List<String> keys, ConversationDeletedEvent event) {
        for (String key : keys) {
            try {
                storageService.delete(key);
            } catch (RuntimeException ex) {
                log.warn("Image file {} of deleted conversation {} could not be removed: {}", key,
                        event.conversationId(), ex.getClass().getSimpleName());
            }
        }
        log.info("Removed {} image files of deleted conversation {}", keys.size(), event.conversationId());
    }
}

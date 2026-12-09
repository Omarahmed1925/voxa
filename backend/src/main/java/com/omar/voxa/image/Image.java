package com.omar.voxa.image;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.Id;
import jakarta.persistence.PostLoad;
import jakarta.persistence.PostPersist;
import jakarta.persistence.Table;
import jakarta.persistence.Transient;
import java.time.Instant;
import java.util.UUID;
import org.springframework.data.domain.Persistable;

/**
 * A stored generated image (V6). The id is assigned by the service (it names the file and the URL before the row is
 * written), so {@link Persistable#isNew} tells Spring Data to insert instead of merging.
 */
@Entity
@Table(name = "images")
public class Image implements Persistable<UUID> {

    @Id
    private UUID id;

    @Column(name = "user_id", nullable = false, updatable = false)
    private UUID userId;

    @Column(name = "conversation_id", nullable = false, updatable = false)
    private UUID conversationId;

    @Column(name = "message_id", nullable = false, updatable = false)
    private UUID messageId;

    @Column(name = "mime_type", nullable = false, length = 20, updatable = false)
    private String mimeType;

    @Column(name = "byte_size", nullable = false, updatable = false)
    private int byteSize;

    @Column(name = "storage_key", nullable = false, length = 64, updatable = false)
    private String storageKey;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Transient
    private boolean fresh = true;

    protected Image() {
        // for JPA
    }

    public Image(UUID id, UUID userId, UUID conversationId, UUID messageId, ImageFormat format, int byteSize,
            String storageKey, Instant createdAt) {
        this.id = id;
        this.userId = userId;
        this.conversationId = conversationId;
        this.messageId = messageId;
        this.mimeType = format.mimeType();
        this.byteSize = byteSize;
        this.storageKey = storageKey;
        this.createdAt = createdAt;
    }

    /** The file name of an image: its id plus the fixed extension of its type. */
    public static String storageKey(UUID id, ImageFormat format) {
        return id + "." + format.extension();
    }

    /** The relative API path stored in {@code messages.image_url} (a host change needs no data fix). */
    public static String url(UUID id) {
        return "/api/v1/images/" + id;
    }

    @PostLoad
    @PostPersist
    void markStored() {
        fresh = false;
    }

    @Override
    public UUID getId() {
        return id;
    }

    @Override
    public boolean isNew() {
        return fresh;
    }

    public UUID getUserId() {
        return userId;
    }

    public UUID getConversationId() {
        return conversationId;
    }

    public UUID getMessageId() {
        return messageId;
    }

    public String getMimeType() {
        return mimeType;
    }

    public int getByteSize() {
        return byteSize;
    }

    public String getStorageKey() {
        return storageKey;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }

    @Override
    public String toString() {
        return "Image[id=" + id + ", conversationId=" + conversationId + ", mimeType=" + mimeType + "]";
    }
}

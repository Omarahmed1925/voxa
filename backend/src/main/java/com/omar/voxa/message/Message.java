package com.omar.voxa.message;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.EnumType;
import jakarta.persistence.Enumerated;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/** A chat message. Never leaves the service layer; controllers return {@code MessageResponse}. */
@Entity
@Table(name = "messages")
public class Message {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    @Column(name = "conversation_id", nullable = false, updatable = false)
    private UUID conversationId;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 9, updatable = false)
    private MessageRole role;

    /** User data: never logged, never in exception messages. */
    @Column(nullable = false, columnDefinition = "text", updatable = false)
    private String content;

    @Enumerated(EnumType.STRING)
    @Column(nullable = false, length = 5, updatable = false)
    private MessageType type;

    @Column(name = "image_url", columnDefinition = "text", updatable = false)
    private String imageUrl;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    /** The client's id of the send (V5), USER rows only; {@code null} for assistant rows and older clients. */
    @Column(name = "client_message_id", updatable = false)
    private UUID clientMessageId;

    protected Message() {
        // for JPA
    }

    /** @param createdAt truncated to microseconds by the caller, the precision Postgres stores */
    public Message(UUID conversationId, MessageRole role, String content, Instant createdAt) {
        this(conversationId, role, content, createdAt, null);
    }

    /** @param clientMessageId the client's id of the send (user messages), or {@code null} */
    public Message(UUID conversationId, MessageRole role, String content, Instant createdAt, UUID clientMessageId) {
        this.conversationId = conversationId;
        this.role = role;
        this.content = content;
        this.type = MessageType.TEXT;
        this.createdAt = createdAt;
        this.clientMessageId = clientMessageId;
    }

    /**
     * An assistant IMAGE message (stage 7): {@code content} is the prompt, {@code imageUrl} the relative API path
     * of the stored image (V6 CHECK: IMAGE if and only if image_url is set).
     */
    public static Message image(UUID conversationId, String prompt, String imageUrl, Instant createdAt) {
        Message message = new Message(conversationId, MessageRole.ASSISTANT, prompt, createdAt, null);
        message.type = MessageType.IMAGE;
        message.imageUrl = imageUrl;
        return message;
    }

    public UUID getId() {
        return id;
    }

    public UUID getConversationId() {
        return conversationId;
    }

    public MessageRole getRole() {
        return role;
    }

    public String getContent() {
        return content;
    }

    public MessageType getType() {
        return type;
    }

    public String getImageUrl() {
        return imageUrl;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }

    public UUID getClientMessageId() {
        return clientMessageId;
    }

    @Override
    public String toString() {
        // No content in logs.
        return "Message[id=" + id + ", conversationId=" + conversationId + ", role=" + role + "]";
    }
}

package com.omar.voxa.conversation;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/** A user's conversation. Never leaves the service layer; controllers return {@code ConversationResponse}. */
@Entity
@Table(name = "conversations")
public class Conversation {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    /** The owner. Every query filters on it; the id alone never identifies a row for a caller. */
    @Column(name = "user_id", nullable = false, updatable = false)
    private UUID userId;

    /** User data: never logged, never in exception messages. */
    @Column(nullable = false, length = ConversationRules.TITLE_MAX_CODE_POINTS)
    private String title;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    @Column(name = "updated_at", nullable = false)
    private Instant updatedAt;

    protected Conversation() {
        // for JPA
    }

    /** @param now truncated to microseconds by the caller, the precision Postgres stores */
    public Conversation(UUID userId, String title, Instant now) {
        this.userId = userId;
        this.title = title;
        this.createdAt = now;
        this.updatedAt = now;
    }

    /** Renaming counts as activity: the conversation moves to the top of the list. */
    public void rename(String newTitle, Instant now) {
        this.title = newTitle;
        this.updatedAt = now;
    }

    public UUID getId() {
        return id;
    }

    public UUID getUserId() {
        return userId;
    }

    public String getTitle() {
        return title;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }

    public Instant getUpdatedAt() {
        return updatedAt;
    }

    @Override
    public String toString() {
        // No title in logs.
        return "Conversation[id=" + id + ", userId=" + userId + "]";
    }
}

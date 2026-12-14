package com.omar.voxa.user;

import jakarta.persistence.Column;
import jakarta.persistence.Entity;
import jakarta.persistence.GeneratedValue;
import jakarta.persistence.GenerationType;
import jakarta.persistence.Id;
import jakarta.persistence.Table;
import java.time.Instant;
import java.util.UUID;

/** A Voxa account. Never leaves the service layer; controllers return {@link UserResponse}. */
@Entity
@Table(name = "users") // "user" is a reserved word in Postgres
public class User {

    @Id
    @GeneratedValue(strategy = GenerationType.UUID)
    private UUID id;

    /** Stored normalized (stripped, lower-case); uniqueness is enforced on lower(email). */
    @Column(nullable = false, length = 254)
    private String email;

    @Column(name = "password_hash", nullable = false, length = 100)
    private String passwordHash;

    @Column(name = "display_name", nullable = false, length = 50)
    private String displayName;

    @Column(name = "created_at", nullable = false, updatable = false)
    private Instant createdAt;

    /** When the user agreed to the AI consent text (V10); written only by {@link AiConsentService}. */
    @Column(name = "ai_consent_at", insertable = false, updatable = false)
    private Instant aiConsentAt;

    /** The consent text version agreed to, or {@code null}; written only by {@link AiConsentService}. */
    @Column(name = "ai_consent_version", insertable = false, updatable = false)
    private Integer aiConsentVersion;

    protected User() {
        // for JPA
    }

    /** @param createdAt truncated to microseconds by the caller, the precision Postgres stores */
    public User(String email, String passwordHash, String displayName, Instant createdAt) {
        this.email = email;
        this.passwordHash = passwordHash;
        this.displayName = displayName;
        this.createdAt = createdAt;
    }

    public UUID getId() {
        return id;
    }

    public String getEmail() {
        return email;
    }

    public String getPasswordHash() {
        return passwordHash;
    }

    public String getDisplayName() {
        return displayName;
    }

    public Instant getCreatedAt() {
        return createdAt;
    }

    public Instant getAiConsentAt() {
        return aiConsentAt;
    }

    public Integer getAiConsentVersion() {
        return aiConsentVersion;
    }

    @Override
    public String toString() {
        // No email or hash in logs.
        return "User[id=" + id + "]";
    }
}

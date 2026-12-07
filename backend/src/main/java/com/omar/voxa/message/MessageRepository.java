package com.omar.voxa.message;

import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

/**
 * Messages of one conversation. Callers resolve the conversation with {@code findByIdAndUserId} first, so every
 * query here is already owner-scoped. All reads are served by ix_messages_conversation_created.
 */
public interface MessageRepository extends JpaRepository<Message, UUID> {

    /** Newest first; the caller asks for size + 1 rows to know {@code hasMore} without a COUNT. */
    @Query("select m from Message m where m.conversationId = :conversationId "
            + "order by m.createdAt desc, m.id desc")
    List<Message> findLatest(@Param("conversationId") UUID conversationId, Pageable pageable);

    /** Keyset: rows strictly older than the cursor (createdAt, id), newest first. */
    @Query("select m from Message m where m.conversationId = :conversationId and "
            + "(m.createdAt < :createdAt or (m.createdAt = :createdAt and m.id < :id)) "
            + "order by m.createdAt desc, m.id desc")
    List<Message> findBefore(@Param("conversationId") UUID conversationId, @Param("createdAt") Instant createdAt,
            @Param("id") UUID id, Pageable pageable);

    Optional<Message> findByIdAndConversationId(UUID id, UUID conversationId);

    /** The user message of an earlier send with this client id (served by ux_messages_conversation_client_message). */
    Optional<Message> findByConversationIdAndClientMessageId(UUID conversationId, UUID clientMessageId);

    /** The first message after the cursor (createdAt, id) with the given role, oldest first. */
    @Query("select m from Message m where m.conversationId = :conversationId and m.role = :role and "
            + "(m.createdAt > :createdAt or (m.createdAt = :createdAt and m.id > :id)) "
            + "order by m.createdAt asc, m.id asc")
    List<Message> findNextByRole(@Param("conversationId") UUID conversationId, @Param("role") MessageRole role,
            @Param("createdAt") Instant createdAt, @Param("id") UUID id, Pageable pageable);
}

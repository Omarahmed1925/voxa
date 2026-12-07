package com.omar.voxa.conversation;

import java.time.Instant;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Pageable;
import org.springframework.data.domain.Slice;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Modifying;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

/** Every query takes the owner's id: a caller can never reach another user's row by id alone. */
public interface ConversationRepository extends JpaRepository<Conversation, UUID> {

    /**
     * The owner's conversations, newest activity first ({@code updated_at DESC, id DESC}, served by
     * ix_conversations_user_updated). A {@link Slice} fetches one extra row to know {@code hasNext}: no COUNT.
     */
    @Query("select c from Conversation c where c.userId = :userId order by c.updatedAt desc, c.id desc")
    Slice<Conversation> findPageByUserId(@Param("userId") UUID userId, Pageable pageable);

    Optional<Conversation> findByIdAndUserId(UUID id, UUID userId);

    /** One statement, no read first. @return the number of rows deleted: 0 means missing or not the owner's. */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("delete from Conversation c where c.id = :id and c.userId = :userId")
    int deleteByIdAndUserId(@Param("id") UUID id, @Param("userId") UUID userId);

    /**
     * Chat activity: bumps {@code updated_at} and, only while the title is still the default, sets the auto-title.
     * One conditional statement, so a rename that raced in is never overwritten.
     *
     * @return 0 when the conversation is missing or not the owner's
     */
    @Modifying(flushAutomatically = true, clearAutomatically = true)
    @Query("update Conversation c set c.updatedAt = :now, "
            + "c.title = case when c.title = :defaultTitle then :autoTitle else c.title end "
            + "where c.id = :id and c.userId = :userId")
    int touchAndAutoTitle(@Param("id") UUID id, @Param("userId") UUID userId, @Param("now") Instant now,
            @Param("defaultTitle") String defaultTitle, @Param("autoTitle") String autoTitle);
}

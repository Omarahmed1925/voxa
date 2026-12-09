package com.omar.voxa.image;

import java.time.Instant;
import java.util.List;
import java.util.Optional;
import java.util.UUID;
import org.springframework.data.domain.Pageable;
import org.springframework.data.jpa.repository.JpaRepository;
import org.springframework.data.jpa.repository.Query;
import org.springframework.data.repository.query.Param;

/** Every read takes the owner's id: a caller can never reach another user's image by id alone. */
public interface ImageRepository extends JpaRepository<Image, UUID> {

    Optional<Image> findByIdAndUserId(UUID id, UUID userId);

    /** Newest first (ix_images_user_created); the caller asks for size + 1 rows to know {@code hasMore}. */
    @Query("select new com.omar.voxa.image.ImageRow(i.id, i.conversationId, m.content, i.createdAt) "
            + "from Image i join Message m on m.id = i.messageId where i.userId = :userId "
            + "order by i.createdAt desc, i.id desc")
    List<ImageRow> findLatest(@Param("userId") UUID userId, Pageable pageable);

    /** Keyset: rows strictly older than the cursor (createdAt, id), newest first. */
    @Query("select new com.omar.voxa.image.ImageRow(i.id, i.conversationId, m.content, i.createdAt) "
            + "from Image i join Message m on m.id = i.messageId where i.userId = :userId and "
            + "(i.createdAt < :createdAt or (i.createdAt = :createdAt and i.id < :id)) "
            + "order by i.createdAt desc, i.id desc")
    List<ImageRow> findBefore(@Param("userId") UUID userId, @Param("createdAt") Instant createdAt,
            @Param("id") UUID id, Pageable pageable);

    /** The files of one of the owner's conversations (ix_images_conversation_id), for clean-up on delete. */
    @Query("select i.storageKey from Image i where i.conversationId = :conversationId and i.userId = :userId")
    List<String> findStorageKeys(@Param("conversationId") UUID conversationId, @Param("userId") UUID userId);
}

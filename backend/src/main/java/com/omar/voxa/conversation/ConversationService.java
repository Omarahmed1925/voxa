package com.omar.voxa.conversation;

import com.omar.voxa.common.error.ConversationNotFoundException;
import com.omar.voxa.conversation.dto.ConversationPageResponse;
import com.omar.voxa.conversation.dto.ConversationResponse;
import java.time.Clock;
import java.time.Instant;
import java.time.temporal.ChronoUnit;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.context.ApplicationEventPublisher;
import org.springframework.data.domain.PageRequest;
import org.springframework.data.domain.Slice;
import org.springframework.stereotype.Service;
import org.springframework.transaction.annotation.Transactional;

/**
 * Owner-scoped conversation CRUD. The user id always comes from the access token; an id that is missing and an
 * id owned by someone else are the same {@link ConversationNotFoundException}. Logs carry ids only, never titles.
 */
@Service
public class ConversationService {

    private static final Logger log = LoggerFactory.getLogger(ConversationService.class);

    private final ConversationRepository conversationRepository;
    private final Clock clock;
    private final ApplicationEventPublisher events;

    public ConversationService(ConversationRepository conversationRepository, Clock clock,
            ApplicationEventPublisher events) {
        this.conversationRepository = conversationRepository;
        this.clock = clock;
        this.events = events;
    }

    @Transactional(readOnly = true)
    public ConversationPageResponse list(UUID userId, int page, int size) {
        Slice<Conversation> slice = conversationRepository.findPageByUserId(userId, PageRequest.of(page, size));
        return new ConversationPageResponse(slice.map(ConversationResponse::from).getContent(), page, size,
                slice.hasNext());
    }

    /** @param title already trimmed and validated; {@code null} means the default title */
    @Transactional
    public ConversationResponse create(UUID userId, String title) {
        String effectiveTitle = title == null ? ConversationRules.DEFAULT_TITLE : title;
        Conversation saved = conversationRepository.save(new Conversation(userId, effectiveTitle, now()));
        log.info("Conversation {} created for user {}", saved.getId(), userId);
        return ConversationResponse.from(saved);
    }

    /** @param title already trimmed and validated */
    @Transactional
    public ConversationResponse rename(UUID userId, UUID conversationId, String title) {
        Conversation conversation = conversationRepository.findByIdAndUserId(conversationId, userId)
                .orElseThrow(ConversationNotFoundException::new);
        conversation.rename(title, now());
        // Flush now so the response reflects exactly what was written.
        Conversation saved = conversationRepository.saveAndFlush(conversation);
        log.debug("Conversation {} renamed by user {}", conversationId, userId);
        return ConversationResponse.from(saved);
    }

    /**
     * Permanent. A second delete of the same id is a 404. Messages and image rows cascade; image files are removed
     * after the commit by the {@link ConversationDeletedEvent} listener (published first, while the rows exist).
     */
    @Transactional
    public void delete(UUID userId, UUID conversationId) {
        events.publishEvent(new ConversationDeletedEvent(userId, conversationId));
        if (conversationRepository.deleteByIdAndUserId(conversationId, userId) == 0) {
            throw new ConversationNotFoundException();
        }
        log.info("Conversation {} deleted by user {}", conversationId, userId);
    }

    private Instant now() {
        return Instant.now(clock).truncatedTo(ChronoUnit.MICROS);
    }
}

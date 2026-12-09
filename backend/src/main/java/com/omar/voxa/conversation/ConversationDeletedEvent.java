package com.omar.voxa.conversation;

import java.util.UUID;

/**
 * Published inside the delete transaction, before the row goes (stage 7): listeners can still read what cascades
 * away (image rows) and act after commit (their files). Ids only.
 */
public record ConversationDeletedEvent(UUID userId, UUID conversationId) {
}

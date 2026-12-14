package com.omar.voxa.report;

import java.util.Collection;
import java.util.HashSet;
import java.util.Map;
import java.util.Set;
import java.util.UUID;
import org.springframework.jdbc.core.namedparam.NamedParameterJdbcTemplate;
import org.springframework.stereotype.Component;

/**
 * Which of a user's messages and images that user reported: the "hide reported content" path of the chat list, the
 * gallery and the AI context (spec 010 A, store review: a report pairs with a filter). Served by
 * ux_content_reports_user_message (user_id first). Joins the caller's transaction when there is one.
 */
@Component
public class ReportedContent {

    private final NamedParameterJdbcTemplate jdbc;

    public ReportedContent(NamedParameterJdbcTemplate jdbc) {
        this.jdbc = jdbc;
    }

    /** The ids among {@code messageIds} that {@code userId} reported (an image report covers its IMAGE message). */
    public Set<UUID> reportedMessages(UUID userId, Collection<UUID> messageIds) {
        if (messageIds.isEmpty()) {
            return Set.of();
        }
        return new HashSet<>(jdbc.queryForList("SELECT message_id FROM content_reports WHERE user_id = :user AND "
                + "message_id IN (:ids)", Map.of("user", userId, "ids", messageIds), UUID.class));
    }

    /** The ids among {@code imageIds} that {@code userId} reported, from the gallery or from the chat. */
    public Set<UUID> reportedImages(UUID userId, Collection<UUID> imageIds) {
        if (imageIds.isEmpty()) {
            return Set.of();
        }
        return new HashSet<>(jdbc.queryForList("SELECT image_id FROM content_reports WHERE user_id = :user AND "
                + "image_id IN (:ids)", Map.of("user", userId, "ids", imageIds), UUID.class));
    }
}

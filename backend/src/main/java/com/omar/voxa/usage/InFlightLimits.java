package com.omar.voxa.usage;

import com.omar.voxa.common.error.ImageInProgressException;
import com.omar.voxa.common.error.TooManyStreamsException;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import java.util.concurrent.atomic.AtomicBoolean;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.beans.factory.annotation.Value;
import org.springframework.stereotype.Component;

/**
 * Per-user caps on work running at once (spec 008 AC8, job 007 carry-forward). In memory, per instance: Voxa runs on
 * one node (a shared store is out of scope). A map entry exists only while the user has something running, so the
 * maps hold at most one entry per running stream or image call.
 * <ul>
 *   <li>Replies: {@code voxa.chat.max-concurrent-streams-per-user} (default 2) AI text calls at once, shared by
 *       {@code /chat}, {@code /chat/stream}, {@code /assist} and {@code /assist/stream} (round 2, security review: a
 *       per-user cap on every paid text call, not only streams). One more answers 429 TOO_MANY_STREAMS (the code keeps
 *       its stage 6 name; its message says "one reply at a time") before any AI call. Taken after the replay check, so
 *       a replay never needs one, and held until the reply is stored or failed.</li>
 *   <li>Paid image calls: {@code voxa.limits.max-concurrent-images-per-user} (default 1); one more answers 429
 *       IMAGE_IN_PROGRESS before any AI call. Held until the image call and its write end, also when the stream
 *       that started it has gone, so a retry cannot pay for a second image of the same turn.</li>
 * </ul>
 */
@Component
public class InFlightLimits {

    private static final Logger log = LoggerFactory.getLogger(InFlightLimits.class);

    /** A held place; {@link #release} is idempotent. */
    public static final class Slot {
        private final ConcurrentHashMap<UUID, Integer> owner;
        private final UUID userId;
        private final AtomicBoolean released = new AtomicBoolean();

        private Slot(ConcurrentHashMap<UUID, Integer> owner, UUID userId) {
            this.owner = owner;
            this.userId = userId;
        }

        public void release() {
            if (released.compareAndSet(false, true)) {
                owner.computeIfPresent(userId, (id, count) -> count <= 1 ? null : count - 1);
            }
        }
    }

    private final int maxStreams;
    private final int maxImages;
    private final ConcurrentHashMap<UUID, Integer> streams = new ConcurrentHashMap<>();
    private final ConcurrentHashMap<UUID, Integer> images = new ConcurrentHashMap<>();

    public InFlightLimits(@Value("${voxa.chat.max-concurrent-streams-per-user:2}") int maxStreams,
            UsageLimitsProperties limits) {
        if (maxStreams < 1) {
            throw new IllegalStateException("voxa.chat.max-concurrent-streams-per-user must be at least 1");
        }
        this.maxStreams = maxStreams;
        this.maxImages = limits.maxConcurrentImagesPerUser();
    }

    /** @throws TooManyStreamsException the user already runs the maximum number of AI text calls */
    public Slot acquireReply(UUID userId) {
        Slot slot = acquire(streams, userId, maxStreams);
        if (slot == null) {
            log.info("Reply refused for user {}: too many replies in progress", userId);
            throw new TooManyStreamsException();
        }
        return slot;
    }

    /** @throws ImageInProgressException the user already runs the maximum number of image calls */
    public Slot acquireImage(UUID userId) {
        Slot slot = acquire(images, userId, maxImages);
        if (slot == null) {
            log.info("Image refused for user {}: an image is in progress", userId);
            throw new ImageInProgressException();
        }
        return slot;
    }

    /** AI text calls (streamed or not) of this user running now (tests). */
    public int replies(UUID userId) {
        return streams.getOrDefault(userId, 0);
    }

    /** Image calls of this user running now (tests). */
    public int images(UUID userId) {
        return images.getOrDefault(userId, 0);
    }

    /** Users with anything running (tests: no leaked entries). */
    public int trackedUsers() {
        return streams.size() + images.size();
    }

    private static Slot acquire(ConcurrentHashMap<UUID, Integer> map, UUID userId, int max) {
        boolean[] taken = {false};
        map.compute(userId, (id, count) -> {
            int current = count == null ? 0 : count;
            if (current >= max) {
                return count;
            }
            taken[0] = true;
            return current + 1;
        });
        return taken[0] ? new Slot(map, userId) : null;
    }
}

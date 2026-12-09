package com.omar.voxa.user;

import com.omar.voxa.security.ActiveUserCheck;
import java.util.UUID;
import java.util.concurrent.ConcurrentHashMap;
import org.springframework.stereotype.Component;

/**
 * {@link ActiveUserCheck} backed by a primary-key lookup, with a short positive cache so most requests (gallery
 * thumbnails, streams) need no query. Account deletion calls {@link #forget} right after its commit, so on this node a
 * deleted user's token is refused immediately; Voxa runs on one node. The cache is bounded (cleared when full).
 * <p>
 * A lookup that started before a {@link #forget} may have read the user before the delete committed; its "exists" is
 * never cached. Every {@code forget} bumps a generation, and a result is cached only if no {@code forget} happened
 * since its lookup began (checked and stored under one lock), so a deleted user is never re-cached as active.
 */
@Component
public class ActiveUsers implements ActiveUserCheck {

    static final long TTL_NANOS = 30_000_000_000L;
    static final int MAX_ENTRIES = 10_000;

    private final UserRepository userRepository;
    private final ConcurrentHashMap<UUID, Long> confirmedUntil = new ConcurrentHashMap<>();
    private final Object lock = new Object();
    private long generation;

    public ActiveUsers(UserRepository userRepository) {
        this.userRepository = userRepository;
    }

    @Override
    public boolean isActive(UUID userId) {
        long now = System.nanoTime();
        Long until = confirmedUntil.get(userId);
        if (until != null && until - now > 0) {
            return true;
        }
        long started;
        synchronized (lock) {
            started = generation;
        }
        boolean exists = userRepository.existsById(userId);
        synchronized (lock) {
            if (!exists) {
                confirmedUntil.remove(userId);
            } else if (generation == started) {
                if (confirmedUntil.size() >= MAX_ENTRIES) {
                    confirmedUntil.clear();
                }
                confirmedUntil.put(userId, now + TTL_NANOS);
            }
        }
        return exists;
    }

    /** The user was deleted: the next request with their token is checked against the database. */
    public void forget(UUID userId) {
        synchronized (lock) {
            generation++;
            confirmedUntil.remove(userId);
        }
    }
}

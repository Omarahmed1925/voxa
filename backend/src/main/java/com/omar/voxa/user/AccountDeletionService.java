package com.omar.voxa.user;

import com.omar.voxa.auth.LoginThrottle;
import com.omar.voxa.auth.validation.AuthRules;
import com.omar.voxa.common.error.PasswordIncorrectException;
import com.omar.voxa.common.error.TokenInvalidException;
import com.omar.voxa.common.error.TokenKind;
import com.omar.voxa.storage.StorageService;
import java.nio.charset.StandardCharsets;
import java.util.List;
import java.util.UUID;
import org.slf4j.Logger;
import org.slf4j.LoggerFactory;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.security.crypto.password.PasswordEncoder;
import org.springframework.stereotype.Service;
import org.springframework.transaction.PlatformTransactionManager;
import org.springframework.transaction.support.TransactionTemplate;

/**
 * {@code DELETE /api/v1/me} (spec 008 AC20-AC23): the user and all their data, in one transaction.
 * <ol>
 *   <li>The password is checked outside any transaction (BCrypt takes about 0.25 s). Wrong: 403 PASSWORD_INCORRECT,
 *       counted in the account's login throttle, so guessing through this endpoint locks it like login does.</li>
 *   <li>One write transaction: the user row is locked first ({@code FOR UPDATE}), which waits for, and then blocks,
 *       every concurrent insert that references the user (an image or message being written by a running turn); then
 *       the storage keys of the user's images are read and the user row is deleted. Conversations, messages, images
 *       rows, usage counters and refresh tokens go with it by FK cascade (every table referencing users or
 *       conversations has ON DELETE CASCADE).</li>
 *   <li>After the commit the image files are deleted, best effort: a failure is logged with a fixed label and never
 *       fails the request. If the transaction fails, no file is touched.</li>
 * </ol>
 * Logs carry the user id and counts only: never the email, password or prompts.
 */
@Service
public class AccountDeletionService {

    private static final Logger log = LoggerFactory.getLogger(AccountDeletionService.class);

    private final UserRepository userRepository;
    private final PasswordEncoder passwordEncoder;
    private final LoginThrottle throttle;
    private final StorageService storageService;
    private final ActiveUsers activeUsers;
    private final JdbcTemplate jdbc;
    private final TransactionTemplate writeTx;

    public AccountDeletionService(UserRepository userRepository, PasswordEncoder passwordEncoder,
            LoginThrottle throttle, StorageService storageService, ActiveUsers activeUsers, JdbcTemplate jdbc,
            PlatformTransactionManager transactionManager) {
        this.userRepository = userRepository;
        this.passwordEncoder = passwordEncoder;
        this.throttle = throttle;
        this.storageService = storageService;
        this.activeUsers = activeUsers;
        this.jdbc = jdbc;
        this.writeTx = new TransactionTemplate(transactionManager);
    }

    /**
     * @throws TokenInvalidException      the user no longer exists (the same 401 as any invalid token)
     * @throws com.omar.voxa.common.error.RateLimitedException the account is locked by failed attempts
     * @throws PasswordIncorrectException the password is wrong (nothing deleted)
     */
    public void delete(UUID userId, String password, String clientIp) {
        User user = userRepository.findById(userId).orElseThrow(() -> new TokenInvalidException(TokenKind.ACCESS));
        String email = user.getEmail();
        // Reserved before the password is checked, so parallel guesses cannot outrun the lock.
        try (LoginThrottle.Attempt attempt = throttle.begin(email, clientIp)) {
            // BCrypt reads only 72 bytes (Spring Security rejects more), so a longer password can never match.
            boolean tooLong = password.getBytes(StandardCharsets.UTF_8).length > AuthRules.PASSWORD_MAX_UTF8_BYTES;
            if (tooLong || !passwordEncoder.matches(password, user.getPasswordHash())) {
                attempt.failed();
                log.info("Account deletion refused for user {}: wrong password", userId);
                throw new PasswordIncorrectException();
            }
            attempt.succeeded();
        }

        List<String> keys = writeTx.execute(status -> {
            List<UUID> locked = jdbc.queryForList("SELECT id FROM users WHERE id = ? FOR UPDATE", UUID.class, userId);
            if (locked.isEmpty()) {
                // Deleted meanwhile by a concurrent request.
                throw new TokenInvalidException(TokenKind.ACCESS);
            }
            List<String> storageKeys = jdbc.queryForList("SELECT storage_key FROM images WHERE user_id = ?",
                    String.class, userId);
            jdbc.update("DELETE FROM users WHERE id = ?", userId);
            return storageKeys;
        });
        activeUsers.forget(userId);
        // The known-good login sources of the deleted account go too (the lockout counters expire on their own).
        throttle.forgetAccount(email);
        int failed = deleteFiles(keys);
        log.info("Account {} deleted: {} image files removed, {} not removed", userId, keys.size() - failed, failed);
    }

    /** @return how many files could not be removed */
    private int deleteFiles(List<String> keys) {
        int failed = 0;
        for (String key : keys) {
            try {
                storageService.delete(key);
            } catch (RuntimeException ex) {
                failed++;
                log.warn("Image file of a deleted account could not be removed: {}", ex.getClass().getSimpleName());
            }
        }
        return failed;
    }
}

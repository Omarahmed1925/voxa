package com.omar.voxa.user;

import static org.assertj.core.api.Assertions.assertThat;
import static org.mockito.ArgumentMatchers.any;
import static org.mockito.Mockito.doAnswer;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.PostgresIntegrationTestBase;
import com.omar.voxa.support.ApiTestClient;
import com.omar.voxa.support.ApiTestClient.Account;
import com.omar.voxa.support.ApiTestClient.Reply;
import java.util.UUID;
import java.util.concurrent.CompletableFuture;
import java.util.concurrent.CountDownLatch;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.atomic.AtomicReference;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;
import org.springframework.test.context.bean.override.mockito.MockitoSpyBean;

/**
 * Security review fix (spec 008 AC22), over real HTTP and Postgres with a forced interleaving: a request's "user
 * exists" lookup reads the row, then account deletion commits and forgets the user, and only then does the first
 * request finish. That stale "exists" must not be cached, so the deleted user's old access token is refused at once.
 */
class ActiveUserCacheRaceIntegrationTest extends PostgresIntegrationTestBase {

    private static final String PASSWORD = "race-pass-8";

    @LocalServerPort
    private int port;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private JdbcTemplate jdbc;

    @MockitoSpyBean
    private UserRepository userRepository;

    @Test
    void aLookupThatReadTheUserBeforeTheDeletionIsNotCachedAsActive() throws Exception {
        ApiTestClient api = new ApiTestClient(port, objectMapper);
        // No consent call: the first authenticated request must be the one held below.
        Account ann = api.registerWithoutConsent("race-" + UUID.randomUUID() + "@example.com", "race", PASSWORD);
        AtomicReference<UUID> blockFor = new AtomicReference<>(ann.id());
        CountDownLatch readDone = new CountDownLatch(1);
        CountDownLatch proceed = new CountDownLatch(1);
        doAnswer(invocation -> {
            // The real read, on the real database (the spied repository is an interface proxy).
            UUID id = invocation.getArgument(0);
            boolean exists = jdbc.queryForObject("SELECT count(*) FROM users WHERE id = ?", Integer.class, id) > 0;
            if (id.equals(blockFor.get()) && blockFor.compareAndSet(ann.id(), null)) {
                // The row was read (exists = true); hold the request here while the account is deleted.
                readDone.countDown();
                proceed.await(10, TimeUnit.SECONDS);
            }
            return exists;
        }).when(userRepository).existsById(any());

        CompletableFuture<Reply> early = CompletableFuture.supplyAsync(() -> {
            try {
                return api.send("GET", "/api/v1/conversations", null, ann.accessToken());
            } catch (Exception e) {
                throw new IllegalStateException(e);
            }
        });
        assertThat(readDone.await(10, TimeUnit.SECONDS)).isTrue();

        Reply deleted = api.send("DELETE", "/api/v1/me", "{\"password\":\"" + PASSWORD + "\"}", ann.accessToken());
        assertThat(deleted.status()).isEqualTo(204);

        proceed.countDown();
        early.get(10, TimeUnit.SECONDS);

        // The early request's stale "exists" was not cached: the old token is refused now.
        Reply after = api.send("GET", "/api/v1/conversations", null, ann.accessToken());
        assertThat(after.status()).isEqualTo(401);
        assertThat(after.code()).isEqualTo("TOKEN_INVALID");
    }
}

package com.omar.voxa;

import static org.assertj.core.api.Assertions.assertThat;
import static org.awaitility.Awaitility.await;

import com.fasterxml.jackson.databind.ObjectMapper;
import com.omar.voxa.support.ApiTestClient;
import com.omar.voxa.support.ApiTestClient.Account;
import com.zaxxer.hikari.HikariDataSource;
import java.time.Duration;
import java.util.ArrayList;
import java.util.List;
import java.util.concurrent.ExecutorService;
import java.util.concurrent.Executors;
import java.util.concurrent.Future;
import java.util.concurrent.TimeUnit;
import javax.sql.DataSource;
import org.junit.jupiter.api.Test;
import org.springframework.beans.factory.annotation.Autowired;
import org.springframework.boot.test.web.server.LocalServerPort;
import org.springframework.jdbc.core.JdbcTemplate;

/**
 * Stage 9 (008 database LOW "connection count"): after heavy parallel traffic every connection of this context's pool
 * goes back to idle (no leak, nothing left "idle in transaction"), and the whole suite's connections stay well under
 * the server limit. That limit (max_connections=400 in {@link PostgresIntegrationTestBase}) is headroom for up to 32
 * cached Spring contexts; the base also lets each pool shrink to 2 idle connections, so cached contexts hold few.
 */
class ConnectionHygieneIntegrationTest extends PostgresIntegrationTestBase {

    @LocalServerPort
    private int port;

    @Autowired
    private ObjectMapper objectMapper;

    @Autowired
    private DataSource dataSource;

    @Autowired
    private JdbcTemplate jdbc;

    @Test
    void connectionsReturnToIdleAfterParallelLoadAndTheSuiteStaysUnderTheServerLimit() throws Exception {
        ApiTestClient api = new ApiTestClient(port, objectMapper);
        ExecutorService pool = Executors.newFixedThreadPool(24);
        try {
            List<Future<Integer>> results = new ArrayList<>();
            for (int i = 0; i < 24; i++) {
                int n = i;
                results.add(pool.submit(() -> {
                    Account account = api.register("hygiene" + n, "hygiene-pass-" + n);
                    api.conversation(account.accessToken());
                    api.send("GET", "/api/v1/conversations", null, account.accessToken());
                    return api.send("GET", "/api/v1/me/usage", null, account.accessToken()).status();
                }));
            }
            for (Future<Integer> result : results) {
                assertThat(result.get(60, TimeUnit.SECONDS)).isEqualTo(200);
            }
        } finally {
            pool.shutdownNow();
        }

        var hikari = ((HikariDataSource) dataSource).getHikariPoolMXBean();
        await().atMost(Duration.ofSeconds(10)).until(() -> hikari.getActiveConnections() == 0);
        assertThat(hikari.getThreadsAwaitingConnection()).isZero();
        await().atMost(Duration.ofSeconds(10)).until(() -> jdbc.queryForObject("""
                SELECT count(*) FROM pg_stat_activity
                WHERE datname = current_database() AND state LIKE 'idle in transaction%'
                """, Integer.class) == 0);
        int clients = jdbc.queryForObject("SELECT count(*) FROM pg_stat_activity WHERE backend_type = 'client backend'",
                Integer.class);
        int limit = jdbc.queryForObject("SELECT setting::int FROM pg_settings WHERE name = 'max_connections'",
                Integer.class);
        assertThat(clients).isLessThan(limit / 2);
    }
}

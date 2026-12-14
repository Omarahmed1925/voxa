VERDICT: PASS

Scope: release review of V1-V10, report/account-deletion SQL, pool config, backup docs. Read-only, suites not run.

### Findings (none blocking)

**LOW: Hikari pool size not set for prod**
- `backend/src/main/resources/application.yml:17-23` (and prod profile ~line 174) sets only `logServerErrorDetail`. The defaults apply: maximumPoolSize 10, connectionTimeout 30 s.
- Long Gemini or streaming calls must not hold a connection. The deletion and report paths use short TransactionTemplate/JdbcTemplate units, so 10 is fine for launch.
- Fix (next iteration): add `maximum-pool-size: ${DB_POOL_SIZE:10}` and `connection-timeout`, and document them in docs/release.md next to Postgres `max_connections`.

**LOW: content_reports hourly limit query has no dedicated index**
- `report/ReportService.java:114` filters `WHERE user_id = ? AND created_at > ?`. It is served by `ux_content_reports_user_message` (user_id prefix) plus a filter on the user's rows.
- That is bounded per user by the hourly cap and the one-row-per-message rule, so it's acceptable. Add `(user_id, created_at)` only if the reports table grows large.

**LOW (docs): deletion Javadoc lists outdated cascade targets**
- `user/AccountDeletionService.java` class Javadoc step 2 lists the cascaded tables but leaves out content_reports. That table does cascade through `fk_content_reports_user_id ON DELETE CASCADE` (V10). Add it to the list.

### Verified
- V10 is additive: nullable columns, the CHECK holds for existing NULL rows, and the new table has FKs to users CASCADE and to messages/images SET NULL. Indexes cover the idempotency lookup (unique on user_id + message_id), the SET NULL lookups (message_id, image_id) and the OPEN queue (partial index). Ordering V1..V10 is linear and forward-only.
- Every user-owned table cascades from users: refresh_tokens, conversations, messages (via conversations), images, usage_counters, content_reports.
- login_failures and login_known_sources have no FK by design. Known sources are removed by `throttle.forgetAccount`, and expired rows by the scheduled cleanup, which uses the last_success_at and window_start indexes.
- Image files are deleted after commit, best effort, using keys read under `FOR UPDATE` on the user row.
- Hot queries are indexed: message keyset paging, gallery keyset paging, conversation list, usage primary key, throttle primary key. The chat/gallery reported-ids lookups are one batched `IN (:ids)` query per page, so there is no N+1.
- All SQL is parameterized (JdbcTemplate `?` / named parameters). Report notes are never logged, and `logServerErrorDetail=false` keeps row data out of exception logs.
- Backups: docs/release.md:20 has the owner write the provider's retention figure into the privacy policy (owner checklist item).
- Deferred LOWs (ix_usage_counters_day, rememberSuccess transaction): the release does not change their risk.

### Applied Rules
- [db] Forward-only, additive migrations; FK ON DELETE matches ownership; index FK columns and hot WHERE/ORDER BY (knowledge/database.md)
- [db] Explicit, short transaction boundaries; no external I/O inside a transaction (knowledge/database.md)
- [security] Parameterized queries; no PII in logs (knowledge/security.md)

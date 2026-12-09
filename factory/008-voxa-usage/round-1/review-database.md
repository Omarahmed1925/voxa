VERDICT: PASS

No blocking issues. Static review of V7, V8, repositories and AccountDeletionService; I did not run the tests.

### Checked and sound
- V7: composite PK (user_id, day) serves every lookup. FK is ON DELETE CASCADE. CHECK >= 0 on both counters. Forward-only.
- V8: PK on a bytea hash with `octet_length = 32`, no FK (intended). `ix_login_failures_window_start` fits the cleanup predicate.
- `UsageCounterRepository.reserve`: a single `INSERT ... ON CONFLICT DO UPDATE ... WHERE col < ? RETURNING`. The row lock serialises concurrent calls, so the limit cannot be overshot. Column names come from the `UsageKind` enum, so there is no injection risk. Values are bound. Auto-commit, so no lock is held across the AI call.
- `release`: `GREATEST(x-1,0)` is atomic. A missing row is a no-op.
- `LoginFailureStore.reserve`: one atomic upsert. The WHERE refuses locked rows and full windows. An expired window or lock restarts at 1. `lockIfReached` and `release` are guarded by `locked_until IS NULL`.
- `AccountDeletionService`: BCrypt runs outside the transaction. The tx does `SELECT ... FOR UPDATE` on the user, reads the image keys, then `DELETE users`. Every referencing table (V2, V3, V4, V6, V7) cascades, so the delete order is irrelevant and the lock scope is one row for a short time. Files are deleted after commit, best effort. A failed commit touches no files. Logs carry the user id and counts only.
- `deleteExpired`: deletes when `window_start <= now - max(window, lock)` and the lock has ended. This is safe because an expired row would restart at 1 anyway.
- `SchemaMigrationIntegrationTest` covers V1-V8 and asserts the V7 and V8 constraints and the cascade.

### Findings
- 🟡 LOW `backend/src/test/.../` (shared test Postgres, `-c max_connections=400`): raising the limit is justified by cached Spring contexts (up to 32, each with its own Hikari pool). It could still mask a pool leak. Suggestion: keep one test that asserts the active connection count returns to 0 after the concurrent reserve and delete paths. Not blocking.
- 🟡 LOW `usage_counters`: rows (one per user per day) are never pruned, so the table grows linearly with active user-days. Cheap to keep (PK-indexed), but consider a retention job (for example, delete rows older than 90 days) later. The index leads with user_id, so a day-based purge would need a scan. Not blocking.
- 🟢 Observation: the `usage_counters`/`login_failures` reserve paths hold a pooled connection for milliseconds only. There is no pool exhaustion risk from them. The delete tx holds a connection only for its short statements, after BCrypt has finished.

### Applied Rules
- [db] Atomic conditional writes instead of read-then-write (knowledge/database.md)
- [db] Constraints and FKs with explicit ON DELETE; forward-only migrations (knowledge/database.md)
- [db] Short transactions, no lock across external calls (knowledge/database.md)
- [security] Parameterised SQL; no emails or PII in storage or logs (knowledge/security.md)

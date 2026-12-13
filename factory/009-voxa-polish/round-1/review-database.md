VERDICT: PASS

No blocking issues. Three non-blocking observations.

### Findings

**LOW: retention delete scans `usage_counters` with no index on `day`**
- `UsageCounterRepository.deleteBefore` filters `day < ?`. The primary key is `(user_id, day)` (V7:10), so the subselect seq-scans, and it does so once per 5,000-row batch.
- Daily at 00:17 and bounded by 30 days of rows, this is acceptable. If the table grows large, add `CREATE INDEX ix_usage_counters_day ON usage_counters (day)` in a later migration.
- Batching by `ctid ... LIMIT` is safe here: each statement auto-commits, the loop ends on a short batch, and old-day rows are never updated concurrently.

**LOW: `LoginFailureStore.rememberSuccess` runs two auto-committed statements (upsert, then trim)**
- `LoginFailureStore.java`, `rememberSuccess`.
- Two concurrent logins for one email can briefly leave more than `keep` rows. The next success trims them, and the newest row is always kept by the `ORDER BY last_success_at DESC` subselect. No correctness risk.
- If a hard cap is wanted, wrap both statements in one transaction, or take `pg_advisory_xact_lock(hashtext(email))`.

**LOW: `deleteExpired` filters on `window_start` and `locked_until` with no index**
- `login_failures` is a small table with a 10-minute cleanup. This is fine, and an index would only add write cost.

### Checked and fine
- **V9 on a populated V8 table:**
  - `ADD COLUMN ... NOT NULL DEFAULT '\x'` uses a constant default. On PG16 it is metadata-only, so no table rewrite.
  - The PK swap to `(email_hash, source_hash)` rebuilds the index inside the Flyway transaction. The table is small and the lock is brief.
  - Existing V8 rows become the empty-source "networks" row and keep their lock, as the SQL comment says.
  - The `CHECK (octet_length IN (0, 32))` is satisfied by the `'\x'` backfill (length 0).
  - The migration is forward-only, which matches the project convention.
- **`login_known_sources`:**
  - The PK `(email_hash, source_hash)` serves the `knownSource` lookup, the upsert and `forgetSources` (it leads with `email_hash`).
  - `ix_login_known_sources_last_success_at` serves the age-based cleanup.
  - The CHECK constraints bound both hashes to 32 bytes.
  - There is no FK, so account deletion calls `forgetSources` explicitly (AccountDeletionService, in the diff).
- **`reserve`:**
  - It is one atomic `INSERT ... ON CONFLICT DO UPDATE ... WHERE ... RETURNING`.
  - It is parameterized, and the PK is the conflict target.
  - The row lock makes the window and cap exact under concurrency. An empty result means refused.
  - `lockIfReached` and `release` are guarded by `locked_until IS NULL` and `GREATEST(..., 0)`.
- **Transactions:** the store documents that no transaction is held around the password check (bcrypt is not run inside a DB transaction). Each method is a single statement, and `rememberSuccess` is the only two-statement one.
- **Test container:** `max_connections=400` against 32 cached contexts at up to 10 connections each is 320, so it has headroom. `minimum-idle=2` and `idle-timeout=10000` shrink idle pools. `ConnectionHygieneIntegrationTest` asserts usage stays under half of 400 and that pools return to idle. I read the settings in `PostgresIntegrationTestBase` and did not run the assertion.
- **Secrets and PII:** only HMACs (32-byte `bytea`) are stored, with no clear email or IP. Logs use a fixed label and a count.

### Applied Rules
- [db] Forward-only, safe migrations; constant defaults avoid rewrites (knowledge/database.md)
- [db] Batch large deletes; index real filter columns (knowledge/database.md)
- [db] Atomic conditional upsert in place of read-then-write (knowledge/database.md)
- [security] Parameterized SQL; no PII in storage or logs (knowledge/security.md)

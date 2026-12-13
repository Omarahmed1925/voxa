VERDICT: PASS

Scope read: V9 migration, LoginFailureStore/LoginThrottle, ChatStreamWorkers, usage retention, diffstat of mobile files (the Dart diffs were not read line by line). No suites run.

### Findings

**LOW: login adds about 4 to 10 autocommit statements, not one transaction**
- `auth/LoginThrottle.java:176-202`: a login runs up to three `reserve` upserts (source, network, total), plus a fourth for the networks row on a first attempt. `LoginFailureStore.java:35`.
- Success then adds `clear`, up to two `release` calls (`LoginThrottle.java:103-119`) and `rememberSuccess` (2 statements, `LoginFailureStore.java:92-104`). Failure adds up to four `lockIfReached` calls (`LoginThrottle.java:240-250`).
- Every statement is a PK lookup or upsert on `pk_login_failures (email_hash, source_hash)` or `pk_login_known_sources`. `knownSource` (`:106`) and the keep-5 DELETE are covered by the PK prefix. I see no seq scan on the login path.
- Cost is one pooled-connection checkout and round trip per statement, roughly 2-5 ms each on the same host. This is acceptable because login is already bcrypt-bound (about 100 ms or more) and rate-limited.
- Optional fix: wrap each phase (reserve, outcome) in one `TransactionTemplate`, or fold the three `lockIfReached` calls into one statement. Not needed to merge.
- Rule: knowledge/backend-performance.md, connection pooling. Check the Hikari pool is at least `maxConcurrent` plus the login burst. Login holds a connection only per statement, so the risk is low.

**LOW: cleanup scans have no supporting index**
- `LoginFailureStore.java:124` filters `window_start` and `locked_until`. V9 adds no index on them, so it is a seq scan every 10 min.
- It is bounded by the failure-row cap that the throttle tests assert (capacity test), so it stays small.
- `ix_login_known_sources_last_success_at` (V9:30) covers `deleteExpiredSources`. Its write overhead is one extra index entry per login success, which is negligible.

**LOW: usage retention is a daily seq scan**
- `UsageCounterRepository.java:60-69`: `DELETE ... WHERE ctid IN (SELECT ctid ... WHERE day < ? LIMIT ?)`. The PK is `(user_id, day)` (V7), so `day < ?` has no index and each batch rescans from the heap start.
- Batching limits lock time (good). Per-batch cost grows with the table, since the dead tuples left behind are rescanned.
- This is fine at current scale and runs once a day. Re-check or add an index on `day` if the table passes about 1M rows. It is not a blocker.

**OK: stream timers**
- `ChatStreamWorkers.java:85-123`: the timer thread now only dispatches. The `io` pool is bounded at `2*maxConcurrent`, and the `pending` CAS caps each stream at one pending beat.
- A rejected deadline is re-dispatched after 50 ms. The cost is one extra hop per tick, and a stuck client no longer stalls other streams' timers. This is an improvement.
- The `io` pool has `allowCoreThreadTimeOut`, so there are no idle threads.
- Shutdown waits up to 30 s for paid work. This only affects stop time.

**OK: Flutter**
- Profile split into `profile_usage_section.dart` and `delete_account_dialog.dart`. This lowers per-widget rebuild scope. `submit_button.dart` was removed in favour of `AppButton`.
- Image viewer and gallery diffs are small (+16 and +19 lines). I saw no per-frame `setState` or layout animation added.

**CI duration**
- Two grep steps of about 1 s. `OpenApiSyncTest` is 3 tests, with no new job. Backend verify took 5:07 locally against the 3:38 CI baseline. Check the pushed run, which build.md already flags as pending.

### Applied Rules
- [backend] Index every lookup and filter path (knowledge/database.md): login path pass, cleanup scans noted.
- [backend] Batch deletes, bounded work per tick (knowledge/backend-performance.md): pass.
- [backend] Keep blocking work off shared scheduler threads: pass.

## Recommendation
Merge. The three LOW items are optional follow-ups.

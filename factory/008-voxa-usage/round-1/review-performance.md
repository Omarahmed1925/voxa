VERDICT: PASS

No blocking issues. Notes, none required for merge:

**LOW: IpRateLimiter.makeRoom is O(n) under the limiter lock when full**
- `backend/.../auth/IpRateLimiter.java:142-170`: at maxKeys=10000 each new address scans the whole map (expired pass, then victim pass, with `keep.contains`).
- A flood of distinct addresses (IPv6 /48 rotation) turns every login into a ~10k-entry scan on one lock. This is microseconds to tens of microseconds, so it is not a real stall, but it is not amortised.
- Optional fix: purge expired windows at most once per second or on the scheduled cleanup, and evict from an insertion-ordered head instead of a full scan.
- Rule: bound in-memory structures (backend-performance.md).

**LOW: extra round trips are as designed and bounded**
- A counted request costs 1 reserve upsert, plus 1 release on a failure path. Autocommit, no transaction held across the AI call, so the counter row lock is held only for the statement. No hot-row contention beyond one user's own concurrent calls, and the concurrency test confirms the limit holds.
- Login: 1 upsert before the password check, then a DELETE on success or an UPDATE on failure, all on a PK. The cleanup uses `ix_login_failures_window_start`, so it is an index range scan every 10 min.
- ActiveUsers: the 30 s positive cache is capped at 10k and cleared when full, so there is no unbounded growth. A cold lookup is 1 PK `existsById`. The two short synchronized blocks are cheap.
- `GET /me/usage` is a single PK read and never writes.

**LOW: test `max_connections=400`**
- `PostgresIntegrationTestBase.java:35`. It only raises the server limit for the shared Testcontainers DB (up to 32 cached contexts x pool of 10). It is not a leak fix. If the stage 8 contexts hold idle pools, `spring.datasource.hikari.maximum-pool-size` set small for tests would be cheaper. Test-only, no production impact.

**Mobile: OK**
- `UsageViewModel.refresh()` coalesces concurrent calls into one request, so there is no request storm. It fires once per finished or failed counted action and on Profile open (plus pull to refresh). There is no polling.
- A refresh keeps the previous value on screen. The `AsyncLoading` state does not flash skeletons, because the Profile shows data during a refresh.
- Minor: `_onFailed` refreshes usage on every failure, including pure network errors that never counted. It is one GET and acceptable.

### Applied Rules
- [backend] Bound in-memory caches and maps; no unbounded growth (backend-performance.md)
- [db] Single atomic statements, PK/indexed access, no long-held transactions (database.md)
- [flutter] Coalesce refreshes; avoid wide rebuilds (flutter-conventions.md Performance)

VERDICT: PASS

# Performance Review: 002-voxa-auth, Round 1

Scope: `git diff main...HEAD` on `factory/002-voxa-auth`. Read-only review, no builds run. Measured numbers are taken from build.md. Knowledge files are unverified seeds: they are cited here but judged on substance.

This is an auth slice with no list endpoints and no images, so pagination, image caching and list virtualization do not apply. Nothing here blocks the merge. The findings below are low-severity notes, and some are for later stages.

## Findings

### Backend

**OK: BCrypt does not hold a DB connection, and the happy path runs exactly one hash**
- `AuthService.java:29-30, 79-93`: `login` is not `@Transactional`, and `open-in-view: false` (`application.yml:9`). The `findByLowerEmail` connection is returned before `passwordEncoder.matches` runs, so a 0.25-0.5 s CPU-bound hash never ties up one of Hikari's 10 default connections.
- The dummy comparison runs only when the user is missing or the password is too long (`:84-87`). The happy path and the wrong-password path each run a single `matches` (`:89`). No case runs two hashes. Measured: 534 ms wrong password vs 590 ms unknown email (build.md E2E §2), so the timings are equalised without doubling the work.
- `register` (`:60-76`) checks `existsByLowerEmail` before `encode`, so a duplicate email costs no hash. The encode also runs outside any transaction.
- `dummyHash` is encoded once in the constructor (`:56`). That adds one BCrypt (about 0.5 s on this host) to backend startup, and only once. The spec asks for this.

**LOW: BCrypt(12) measures about 0.5 s on this host, about twice the figure in the comments**
- `PasswordConfig.java:12` and `AuthService.java:29` say "about 0.25 s". The unknown-email path is essentially one indexed SELECT plus one BCrypt, and it took 590 ms end to end (build.md E2E §2). So one hash is about 0.5 s on the Docker Desktop VM. Spec §5.4 asked for "the measured time in build.md". build.md records only end-to-end latency, not the isolated hash time.
- Impact: this is acceptable login latency (OWASP recommends a minimum of 10 and as high as the hardware tolerates). But each login holds one CPU core for about 0.5 s, so a host handles roughly 2 logins/s per core before Tomcat threads start queueing. Stage 8 rate limiting is the right mitigation.
- Suggestion (not required this round): fix the two comments to match the measurement. Before release, measure on the deployment host and reconsider 11 vs 12 if p50 is above about 0.5 s. Rule: `backend-performance.md` "Load test before production".

**OK: access-token verification never touches the DB**
- `JwtService.java:40-43`: the key and `JwtParser` are built once. `parse` (`:57-73`) is an in-memory HMAC-SHA256 verification, costing microseconds.
- `JwtAuthenticationFilter.java:38-65` has no repository access. The filter is not a bean (`SecurityConfig.java:64-65`), so it does not run twice per request.

**OK: `/me` is one primary-key lookup with no N+1**
- `UserService.java:22-27` does a single `findById` (PK `users_pkey`) in a read-only transaction. The spec requires it (§5.5, unknown user → `TOKEN_INVALID`).
- `User` has no associations, and `RefreshToken.userId` is a plain column (`RefreshToken.java:24-25`), so nothing can lazy-load. Rule: `backend-performance.md` "Eagerly load related data / prevent N+1".

**OK: every refresh-path query is indexed, and revoke-all is a single UPDATE**
- Lookup by hash: `RefreshTokenRepository.java:13` `findByTokenHash` is served by the unique constraint index `uq_refresh_tokens_token_hash` (`V2__users_and_refresh_tokens.sql:19`, confirmed by `\d refresh_tokens` in build.md E2E §1).
- Rotation compare-and-set: `:19-21`, an UPDATE by PK.
- Logout: `:24-27`, a single UPDATE by unique hash.
- Revoke-all: `:30-32`, a single bulk `UPDATE ... WHERE user_id = ? AND revoked = false`, served by `ix_refresh_tokens_user_id` (`V2:22`), not N entity updates. It is called once per reuse (`RefreshTokenService.java:91-96`).
- Email lookups use `lower(u.email) = :email` (`UserRepository.java:12,15`), which matches the expression index `ux_users_email_lower` (`V2:11`).
- Hashing (`RefreshTokenService.java:99-106`, SHA-256 plus `MessageDigest.getInstance` per call) and `SecureRandom.nextBytes` (NativePRNG on Linux, non-blocking) cost microseconds.
- Rules: `database.md` "Index WHERE columns"; `backend-performance.md` "Eagerly load ... batch queries".

**LOW (note): refresh uses two transactions where one would do**
- `AuthService.java:99-104`: `rotate` (SELECT, UPDATE, INSERT in one transaction) is followed by a separate `userRepository.findById` in its own auto-commit transaction. That is two pool checkouts and 4 statements in total.
- Impact is negligible at this stage. If refresh volume grows (every active device refreshes every 15 min), the user lookup could move into the rotate transaction. This is optional.

**LOW (note, already pending): `refresh_tokens` grows without bound**
- No row is ever deleted (spec §4, build.md "Pending"). One continuously active device rotates about 96 times a day, so a heavy user collects tens of thousands of rows over months.
- Point lookups stay O(log n). The costs are that the unique hash index and the table keep growing, and `revokeAllForUser` scans every row of that user through `ix_refresh_tokens_user_id` (it filters `revoked = false` after the index lookup).
- When the cleanup job lands, delete `expires_at < now()` rows (and old revoked rows) in batches. Optionally add a partial index `ON refresh_tokens(user_id) WHERE NOT revoked`. Rules: `database.md` (bounded tables and indexes), `backend-performance.md` "Move slow operations to background jobs".

**OK: Hikari defaults are fine**
- There is no `spring.datasource.hikari.*` override (`application.yml`). Defaults: pool of 10, `connectionTimeout` 30 s, `idleTimeout` 10 min, `maxLifetime` 30 min. These meet `backend-performance.md` "Use connection pooling" and "Set connection timeouts (idle 5-10 min)".
- Because BCrypt runs outside transactions, connection hold times are milliseconds. This matches spec §11 "default Hikari; no tuning needed".

**OK: auth responses are not cached**
- `SecurityConfig` does not disable `headers()`, so Spring Security's default `Cache-Control: no-cache, no-store, max-age=0, must-revalidate` applies to token responses. That is correct for credentials (`backend-performance.md` "Set Cache-Control appropriately ... private/no-store for user-specific").
- Compression is irrelevant here: the payloads are under 1 KB.

### Mobile

**OK: the interceptor does not serialize requests**
- `auth_interceptor.dart:22` extends `Interceptor`, not `QueuedInterceptor`, so independent authenticated requests run concurrently. Only the refresh is coalesced, through the shared `_refreshInFlight` future (`:103-107`). N concurrent `TOKEN_EXPIRED` failures cause 1 refresh and N replays (tested in `auth_interceptor_test.dart`).
- The refresh goes through a separate Dio (`dio_factory.dart:48-56`), so it cannot recurse.

**LOW (note for stage 3+): a secure-storage read on every authenticated request**
- `auth_interceptor.dart:49` calls `_tokenStorage.readAccessToken()` in every `onRequest` with `requiresAuth`, and `:76` reads again on each 401. `SecureTokenStorage._read` (`secure_token_storage.dart:50-61`) goes to the platform channel plus Keystore/Keychain decryption every time, with no in-memory cache.
- Today only `/me` is authenticated, so this is negligible. From stage 3 on (conversation list, chat, SSE, images), each call pays a platform-channel round trip, typically a few ms and more on cold Keystore. Bursts of parallel requests each do their own decrypt.
- Suggestion for when those stages land: add a write-through in-memory cache in `SecureTokenStorage`, filled on first read and updated by `saveTokens`/`clear`. The interface (`token_storage.dart`) does not need to change. Rule: `flutter-conventions.md` Performance (keep frame and IO work off hot paths).
- Minor: `saveTokens` and `clear` do two sequential platform calls each (`:36-37`, `:42-43`). This is fine: it is rare, and it keeps the order deterministic.

**OK, with a note: splash sequencing**
- `splash_view_model.dart:27-51` runs health, then storage read, then `/me`, strictly in sequence. Spec AC1p mandates this order (health first; if it fails, show the stage-1 error view), so the sequential waits are by design and not unnecessary.
- Cold start with a stored session costs 2 RTTs (health + `/me`). After the access token has expired it costs 4 (health + `/me` 401 + refresh + replay). The local storage read is cheap compared with those.
- Possible later optimisation (do not change now): start the storage read concurrently with health, or skip the separate health call once `/me` itself proves reachability. Both would change the AC1p semantics.

**OK: no rebuild on every keystroke in the forms**
- Login and Register keep text in `TextEditingController`s and never call `setState` on change. `setState` runs only in `_submit` (`login_screen.dart:55-69`, `register_screen.dart:42-53`).
- `AutovalidateMode.onUserInteraction` re-runs only the edited `FormField`'s validator, not the screen.
- The screen-level `ref.watch(loginViewModelProvider)` (`login_screen.dart:73`, `register_screen.dart:75`) rebuilds only on submit transitions (loading/error/data).
- The show/hide toggle is local `setState` inside `PasswordField` (`password_field.dart:50`), so only that field rebuilds.
- `const` widgets are used for spacers and banners. `HomeScreen` watches `authStateProvider` (`home_screen.dart:27`), which changes only on login/logout.
- Rule: `flutter-conventions.md` "Jank prevention ... minimize rebuilds".

**OK: the router is built once**
- `app_router.dart:38-46` uses `ref.listen` + `refreshListenable` and `ref.read` inside `redirect`, so `GoRouter` is never recreated on auth changes.

**Note: bundle and APK size**
- `flutter_secure_storage ^11.2.0` pulls in `jni`, `jni_flutter`, `objective_c`, `hooks`/`code_assets` and the `path_provider_*` family transitively (`pubspec.lock`). `jni` ships a native `.so` per ABI.
- This is not measured here because no builds were run. It is probably in the low hundreds of KB, which is acceptable for a required dependency.
- Suggestion: record `flutter build apk --analyze-size` (or the split-per-ABI size) once in a later job to get a baseline.

## Applied Rules
- [backend] Use connection pooling; set connection timeouts (`knowledge/backend-performance.md` Connection Management): Hikari defaults, with BCrypt outside transactions.
- [backend] Eagerly load related data / prevent N+1 (`knowledge/backend-performance.md` N+1 Query Prevention): `/me` is 1 PK query, there are no associations, and revoke-all is 1 bulk UPDATE.
- [backend] Set HTTP Cache-Control appropriately (`knowledge/backend-performance.md` HTTP & Caching): Spring Security's default `no-store` on token responses.
- [backend] Move slow operations to background jobs (`knowledge/backend-performance.md` Async): the expired-token purge is pending, so this is a note.
- [backend] Load test before production (`knowledge/backend-performance.md` Load Testing): the BCrypt cost needs measuring on the target host, so this is a note.
- [db] Index WHERE columns; add constraints (`knowledge/database.md`): `uq_refresh_tokens_token_hash`, `ix_refresh_tokens_user_id`, `ux_users_email_lower` all serve the actual queries.
- [flutter] Jank prevention / minimize rebuilds (`knowledge/flutter-conventions.md` Performance): controller-based forms, scoped `setState`, router not recreated.
- [flutter] SKILL.md §17 anti-patterns (parallel refreshes, refresh recursion): single-flight shared future and a separate refresh Dio.

## Recommendation
PASS. Nothing needs to change for merge. Optional, low-cost follow-ups:
1. Correct the "about 0.25 s" comments (`PasswordConfig.java:12`, `AuthService.java:29`) to the measured value of about 0.5 s on this host, or record the isolated hash time.
2. Before stage 3 adds many authenticated calls, add an in-memory write-through cache to `SecureTokenStorage`.
3. When the refresh-token cleanup job is scheduled, delete in batches and consider a partial index on active tokens.

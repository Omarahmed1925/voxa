VERDICT: PASS

## Code review - 002-voxa-auth, round 1

Reviewed `git diff main...HEAD` (backend, mobile, CI), spec.md, build.md, CLAUDE.md commands, flutter SKILL (Riverpod in place of Cubit). Tests were not rerun. build.md shows 130 backend and 113 mobile tests passing locally (the integration tests ran, not skipped) and CI run 47665833694 green on 076d911, as the caller stated.

### Findings (no blocking issues)

**Backend**
- Structure matches spec §5.1 (feature-first `auth/ user/ security/ config/ common/error/`). Controllers (`AuthController.java`, `MeController.java`) return `AuthResponse` / `UserResponse` records only. Entities stay in the service layer (`UserResponse.from(user)` in `AuthService.response`, `UserService.getCurrentUser`). Controllers hold no logic. (swe-conventions: layering / DTOs)
- Transactions are placed correctly.
  - `AuthService` is deliberately not transactional, so BCrypt does not hold a DB connection. The class Javadoc explains why.
  - `RefreshTokenService.rotate` is `@Transactional(noRollbackFor = TokenInvalidException.class)` (`:68`). Reuse revoke-all therefore commits, and the integration test asserts this against the DB.
  - Rotation uses an atomic `update ... where revoked = false` (`RefreshTokenRepository.revokeIfActive`), which closes the concurrent double-rotate race. `revoke` is a separate idempotent transaction that never triggers reuse detection.
  - `UserService.getCurrentUser` is `readOnly = true`.
- `@ConfigurationProperties` is validated well.
  - `JwtProperties` is a `@Validated` record with class-level `@ValidJwtProperties`, chosen so Boot's failure report never prints the secret (explained in Javadoc). It has a redacting `toString`. TTLs are checked for positivity.
  - `DatabaseProperties` gets an env-var-naming message, and `DatabaseConfig` makes the `DataSource` depend on it.
  - The profile-dependent placeholder policy lives in `JwtSecretPolicy`, separate from the bind-time validation.
- `GlobalExceptionHandler` builds bodies from `ErrorCode` (status, code, message server-side). 401s carry `WWW-Authenticate` through `AuthChallenge`. `ConstraintViolation` uses the leaf name (`:92-96`), with a test. Code/status mapping matches spec §3.3. `ResponseEntityExceptionHandler` is extended, so Spring's own statuses are kept.
- `JwtAuthenticationFilter` never writes a response. It records the error in a request attribute and the entry point reports it only on protected endpoints. It is deliberately not a bean (no double registration, documented). The filter is a clean design.
- Error handling and logging are sound: the dummy-BCrypt timing equaliser, the over-72-byte path that skips the encoder, the unique-index race mapped to `EmailTaken`, the reuse WARN with user id only, and `toString` redaction on the DTOs.
- Tests cover what the spec asks for.
  - Unit: `RefreshTokenServiceTest` (rotation, reuse, conditional-update-0, expired, logout), `AuthServiceTest`, `JwtServiceTest`.
  - `@WebMvcTest`: `AuthControllerTest` (23 tests) and `MeControllerTest` cover every error code.
  - Real Postgres: `AuthFlowIntegrationTest` and `SchemaMigrationIntegrationTest`.
  - Carry-forward 4 and 6 are covered.
  - No `@Disabled` or `disabledWithoutDocker` anywhere in the tests. `PostgresIntegrationTestBase` Javadoc says it fails loudly without Docker.

**CI (`.github/workflows/ci.yml`)**
- Backend job: `setup-java@v6` (temurin 21, maven cache) then `./mvnw -B verify`, directly on the runner. Testcontainers therefore uses native Docker.
- Because the integration tests cannot skip, a missing Docker would fail the build rather than pass silently. The build.md log excerpt shows both `*IntegrationTest` classes ran. Good.
- Permissions are least-privilege (`contents: read`), and a concurrency group is set.

**Mobile**
- Layering is clean. `domain/` imports nothing from `data/`, `presentation/`, Flutter or Dio (grep confirmed). `presentation/` imports no `data/` or Dio. The wiring lives only in `core/di/providers.dart`. DTO to model mapping is in `data/mappers` (null and invalid-date fields become `ServerException.invalidResponse`). The repo exposes `User`, so tokens stop at the repo. The use cases are thin, as the skill expects.
- `AuthInterceptor` is correct for the cases that matter.
  - The refresh goes through a separate Dio with no `AuthInterceptor`.
  - Single flight uses `_refreshInFlight ??= ...whenComplete(null)`.
  - A late stale 401 is replayed with the stored token instead of refreshing again.
  - The replay is marked `retried`, and `/auth/*` is excluded, so there is no loop.
  - A 400/401 on refresh clears tokens and emits one event. A transport failure keeps tokens and surfaces a network error.
  - A malformed refresh body ends the session, which avoids a later reuse-detection trigger.
  - There are 13 interceptor tests, including concurrency.
- Auth state is a sealed `AuthState` in a Riverpod `Notifier`. It listens to `SessionEvents`, with the subscription cancelled in `onDispose`. The go_router `redirect` is a pure, unit-tested function (`authRedirect`). The router is built once and refreshed via a listenable instead of `watch`, with a comment explaining why.
- `SplashViewModel.retry()` (carry-forward 3) now uses `AsyncValue.guard` and `ref.mounted`. It has a widget test with `StateError` (`splash_screen_test.dart:81-100`).
- Validators mirror the backend (`runes`, `utf8` byte length, `\p{L}`, ASCII digit) and share cases with the backend test. Login validates "required" only. The login screen shows `INVALID_CREDENTIALS` as a form banner, not on a field. Widget tests cover validation and error display.
- No leftover debug code: no `print(` / `debugPrint(` / TODO in `mobile/lib`. Debug logging is `kDebugMode`-only with headers and bodies off, and a test checks this.

**Commit 7f2cbe4 does not compile alone.** This does not matter for the verdict. The head and every pushed head from 230f77c on are green, and the builder disclosed it. It only affects `git bisect` across that one commit. Merge by squash, or keep the two mobile commits adjacent (they already are).

### Non-blocking suggestions (🟢)
- 🟢 `splash_view_model.dart:15-20`: `build()` wraps `_restoreSession` in `AsyncValue.guard` and then rethrows the error. `AsyncNotifier.build` already turns a thrown error into `AsyncError`, so the guard is redundant. Either simplify to `await _restoreSession()` or leave it, since it matches the spec's wording. This is cosmetic.
- 🟢 `auth_interceptor.dart` `_endSession` (about `:178`): reading the refresh token and clearing storage are two awaits, so two concurrent non-refreshable 401s (for example two `TOKEN_INVALID` responses at once) can both see `hadSession == true` and emit two events. This is harmless because the state is set to the same value twice. A synchronous "ending" flag would make it exactly-once. The refresh path is already single-flight, so the spec's "one event" case holds.
- 🟢 `auth_interceptor.dart` `_refresh`: `on Object { _endSession }` also swallows programming errors (for example a `TypeError` in the DTO parse) and logs the user out. This is defensible, but narrowing it to `ServerException` / `FormatException` would surface real bugs in tests.
- 🟢 `JwtSecretPolicy.isPlaceholder` treats any secret containing `change-me` as a placeholder. This is conservative and fails safe, but a real secret that contains that substring would be refused in prod. This is very unlikely and not worth fixing now.
- 🟢 A stale in-flight request from a previous session that returns `TOKEN_INVALID` after a fresh login would end the new session (`_endSession` clears the new tokens). This is a narrow edge. Consider comparing the sent token against the stored one, as the `TOKEN_EXPIRED` path already does, before ending the session.
- 🟢 `AuthService.refresh`: if the user row vanishes after `rotate` commits, the token is already consumed and the caller gets `TOKEN_INVALID`. That is fine, because the FK cascade makes it effectively unreachable.

### Recommendation
Ready to proceed. No rework is needed; the 🟢 items are optional follow-ups for a later stage.

VERDICT: PASS

Tests: not rerun. build.md shows `./mvnw -B test` 398/0 failures (JDK 21 image, Testcontainers) and `dart format` + `flutter analyze` + `flutter test` 678 passing; the output is consistent and not doubtful. I read the production code on every path below and checked that the claimed real-path tests use `PostgresIntegrationTestBase` (real HTTP, real Postgres, no clock sleeping; the only `Thread.sleep` calls are inside scripted AI fakes).

Verified correct (no action):
- Reserve/refund: `UsageCounterRepository.reserve` is one atomic upsert with `WHERE count < limit`; `release` is `GREATEST(x-1,0)`; `Reservation.settle` is idempotent, never throws (AC6), and uses the reservation's own day (midnight-safe). `/chat`, `/chat/stream`, `/image`, `/assist` (both kinds) keep the unit only when `Stored.written()`; a duplicate-send twin, a deleted conversation and every provider failure give it back. Stream cleanup runs in a wrapper around `task.run()` (also when cancelled before start), and clears the interrupt flag first.
- Replay is resolved in `prepare` before the slot and quota, so it is free at the limit. Check order matches AC4 (404, replay, stream cap, quota); `/image` keeps 007's replay-before-503 (documented).
- Deletion: password check is throttled before the transaction. The transaction locks the user row `FOR UPDATE`, reads the storage keys and deletes the user; files are deleted after commit, best effort, with fixed-label logs. `ActiveUsers.forget()` follows the commit, and the generation stamp closes the lookup-then-cache race. `reserve` maps the FK violation to 401.
- Login throttle: one atomic reserve before the password check, settled by success, failure or close; the key is a SHA-256 of the email and is unaffected by account existence. Mobile: tokens cleared only after the 204; TTS pref, image cache and session-bound providers cleared; failures keep the session.

Findings (all non-blocking):

**🟢 `UsageService.exhausted` returns an exception instead of throwing or returning a boolean**
- `usage/UsageService.java` (`exhausted`), used in `AssistService.stream`. A method returning an exception object is a surprising API.
- Fix: return `boolean isExhausted(...)` and let the caller build or throw the exception (the caller currently only checks for null and rethrows).

**🟢 Pre-stream race in `/assist/stream`**
- `AssistService.stream` preflight uses two non-atomic reads (`exhausted` chat and image). That is acceptable because the reserve on the stream thread decides. A stream that passes the preflight but then fails on its reserve returns an SSE `error` event rather than a JSON 429. This is a documented deviation; it is worth one line in the OpenAPI text of `/assist/stream`.

**🟢 Unmapped `TokenInvalidException` on the stream thread**
- `ChatStreamService.Session.run` catches `AiProviderException | LimitException`. A user deleted during an assist `hold(reserveChat)` makes `reserve` throw `TokenInvalidException` (an `ApiException`), which falls into the generic RuntimeException branch. Nothing leaks, because cleanUp runs and no rows are written. The only effect is a generic error event for a deleted user.
- Fix (optional): catch `ApiException` in that branch.

**🟢 `ChatService.store`/`storeImage` rethrow when `clientMessageId == null`**
- A DataIntegrityViolation caused by the FK to a deleted user (no clientMessageId) becomes a 500. The `FOR UPDATE` lock in deletion makes this practically unreachable, and the stream path already has the guard.

**🟢 Size**
- `mobile/lib/presentation/screens/profile_screen.dart` (559 lines) holds the screen, the bars and `DeleteAccountDialog`. Split the dialog and usage bar into `widgets/` in the next iteration.

UI checklist: no `showSnackBar`, no page-level `CircularProgressIndicator`, no motion literals in lib code (one `Duration(milliseconds:)` in a test pump, which is fine). Overflow tests exist at 320x640 and 1280x800 at text scales 1.0 and 2.0.

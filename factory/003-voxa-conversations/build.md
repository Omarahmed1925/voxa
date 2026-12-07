## Implementation Summary (job 003, Phase A + B, round 1)

### Files Changed
- **Backend:**
  - `db/migration/V3__conversations.sql`, plus the `conversation/` package (entity, rules, repository with a Slice page query, service with a `Clock`, `@Validated` controller, redacted DTOs);
  - `ErrorCode.CONVERSATION_NOT_FOUND` and its exception;
  - in compose, `postgres -c log_error_verbosity=terse`.
- **Mobile design (Phase A, owner-approved 2026-12-06):** `core/theme/*` (tokens, `StatusColors`, `ToastColors`, motion, `AppSizes`), `lib/widgets/*` (button, ink toast, dialog, state view, skeleton, list row, paginated footer), `dev/` specimen, `DESIGN_SYSTEM.md`, `design/direction.md`.
- **Mobile feature:**
  - `domain/` (model, page, repo, 4 use cases);
  - `data/` (DTOs, mapper, remote data source, repo impl, endpoints);
  - `core/storage/cached_token_storage.dart`, `auth_interceptor.dart`;
  - `conversations_view_model.dart`, `home/conversation_dates.dart`, `screens/home_screen.dart`;
  - `error_reporting.dart`, `app_exception.dart` (toString), `dio_factory.dart` (debugPrint).
- **Docs:** `README.md` (Conversations API, Known limitations, terse note), `docs/voxa-spec.md` (403 changed to 404), `docs/openapi.yaml`.

### Tests Added
- **Backend (165 in total):**
  - `ConversationServiceTest` (8), `ConversationControllerTest` (17);
  - `ConversationFlowIntegrationTest` (two users, 3 pages, cross-user 404, cascade, log capture with a sentinel title and a negative control);
  - `SchemaMigrationIntegrationTest` for V3;
  - `DuplicateEmailIntegrationTest`: the Postgres log under terse, plus a negative control at default verbosity.
- **Mobile (359 in total):**
  - view model (13), data source (13), token cache (6), stale-token interceptor (2);
  - `home_screen_test` (~48: every state, the footer, create, rename validation, delete confirm and cancel, swipe, semantics actions, the overflow matrix at 320/1280 × 1.0/2.0 × light/dark, FAB jitter, bar alignment);
  - toast, contrast and button tests;
  - `dio_logging_test` and `app_log_capture_test`, each with a negative control.

### Implementation Notes
- **Temporary tap behavior (incomplete by design):** tapping a conversation shows the info toast "Chat arrives soon" until stage 4. It is listed in README "Known limitations".
- **Self-check found and fixed 2 bugs on the device (with tests):**
  - the FAB came back extended after fling jitter at the list end;
  - the bar title was not aligned with the centered list at expanded width.
- **Capture:** adb `screencap` on emulator-5554 (Pixel 10 Pro Fold) against `docker compose`. The skeleton, error and footer states use a local pass-through proxy that holds or drops requests (`evidence/capture-fault-proxy.py`).
- **Not yet verified:** CI has not run on this branch (nothing pushed). Everything here is from local runs.

### Carry-forward
- ✓ 002 #16 token cache: `CachedTokenStorage` writes through and reads the store only when the cache is cold (test: a second read does not hit the fake).
- ✓ Stale TOKEN_INVALID: the session ends only if the failed token is still the stored one. A late 401 for an old token is replayed once and the new session survives.
- ✓ 002 #10 / log follow-up 4: compose runs Postgres with terse error verbosity. A container-log assertion checks it, with a default-verbosity negative control, and the README has a note for managed Postgres.
- ✓ Log follow-up 1: `dio_logging_test` captures the production `debugPrint` branch, with a token and a password in the request.
- ✓ Log follow-up 2:
  - **Sink:** dio's `LogInterceptor.onError` logs `'$err'`, and `DioException.toString` embeds `ServerException.toString`, which included the message.
  - **Fix:** that line is now `ServerException(statusCode: 401, code: INVALID_CREDENTIALS)` only.
- ✓ Log follow-up 3: login and Home error flows run under capture (no tokens, passwords, emails or titles). In the negative control, logging the sentinel makes the assertion fail.
- ✓ Log follow-up 5: `captureErrors()` wraps `FlutterError.onError`, `PlatformDispatcher.onError` and `debugPrint`. `ErrorReporting.install()` logs only the type, status and code.
- DEFER 002 #1-9: release blockers for stage 8 and release prep.
- DEFER #11-15: stage 8 hardening; unrelated to conversations.
- DEFER #17 and #18: polish pass. #19 is a human check, #20 is stage 8, #21 is `/improve`.

### Acceptance Criteria Status
- ✓ 1 Gate: Phase A was approved by the owner before any Home work.
- ✓ 2 Empty state: "New chat" creates a conversation at the top.
- ✓ 3 Paging: correct `hasNext`; 400 for size 51 or 0 and for page -1.
- ✓ 4 Titles: default, 100 code points, 101 rejected, controls rejected; PATCH bumps `updated_at`.
- ✓ 5 Cross-user: 404 that looks like a random id; malformed id gives 400; no token gives 401 (see `evidence/e2e-curl.txt`).
- ✓ 6 Delete: always confirmed (swipe, menu, semantics); a second DELETE gives 404.
- ✓ 7 States and pagination: all states, §4A pagination, inline rename validation.
- ✓ 8 Feedback: `AppToast` only, tokens only.
- ✓ 9 Layout: compact and expanded widths, 48 dp targets, AA contrast, 200% text, reduced motion, semantics.
- ✓ 10 Tap toast: listed in README and above.
- ⏳ 11 Visual: the visual loop is pending. Real screenshots are in [evidence/README.md](evidence/README.md), with the 6 answers per screen.
- ✓ 12 Carry-forward rows: done above.
- ◐ 13 Tests: local suites and the end-to-end check pass; CI is not run yet.

### Test output (last lines)
```
backend: ./mvnw -B verify (maven:3.9-eclipse-temurin-21)
[INFO] Tests run: 165, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
[INFO] Total time:  01:03 min
mobile: dart format --set-exit-if-changed lib test → Formatted 133 files (0 changed)
mobile: flutter analyze → No issues found! (ran in 3.6s)
00:22 +358: .../home_screen_test.dart: every Home text is plain: no exclamation marks
00:22 +359: All tests passed!
```

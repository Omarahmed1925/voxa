## Implementation Summary (job 003, Phase A + B, round 1)

### Files Changed
- **Backend:** `V3__conversations.sql`, the `conversation/` package (entity, rules, Slice repository, service with a `Clock`, `@Validated` controller, redacted DTOs), `ErrorCode.CONVERSATION_NOT_FOUND`, and in compose `postgres -c log_error_verbosity=terse`.
- **Mobile design (Phase A, owner-approved 2026-12-06):** `core/theme/*` (tokens, `StatusColors`, `ToastColors`, `AppSizes`), `lib/widgets/*` (button, ink toast, dialog, state view, skeleton, row, footer), `dev/` specimen, `DESIGN_SYSTEM.md`, `design/direction.md`.
- **Mobile feature:**
  - `domain/` (model, page, repo, 4 use cases) and `data/` (DTOs, mapper, data source, repo, endpoints);
  - `cached_token_storage.dart`, `auth_interceptor.dart`, `conversations_view_model.dart`, `conversation_dates.dart`, `home_screen.dart`;
  - `error_reporting.dart`, `app_exception.dart` (toString), `dio_factory.dart` (debugPrint).
- **Docs:** `README.md` (API, Known limitations, terse note), `docs/voxa-spec.md` (403 changed to 404), `docs/openapi.yaml`.

### Tests Added
- **Backend (165 in total):**
  - Service (8) and Controller (17) tests;
  - `ConversationFlowIntegrationTest` (2 users, 3 pages, cross-user 404, cascade, log capture with a sentinel and a negative control);
  - V3 schema tests;
  - Postgres-log check with a negative control.
- **Mobile (359 in total):**
  - view model (13), data source (13), token cache (6), stale-token interceptor (2);
  - `home_screen_test` (~48: all states, the footer, create, rename, delete and swipe, semantics, the 320/1280 × 1.0/2.0 × light/dark matrix, FAB jitter, bar alignment);
  - toast, contrast and button tests;
  - log-capture tests, each with a negative control.

### Implementation Notes
- **Temporary tap (incomplete by design):** tapping a row shows the info toast "Chat arrives soon" until stage 4 (README "Known limitations").
- **Self-check found and fixed 2 bugs on the device, with tests:** the FAB came back extended after fling jitter at the list end, and the bar was not aligned with the centered list at expanded width.
- **Capture:** adb `screencap` on emulator-5554 against `docker compose`. The skeleton, error and footer states go through a local pass-through proxy (`evidence/capture-fault-proxy.py`).
- **Not yet verified:** CI has not run (nothing pushed).

### Carry-forward
- ✓ 002 #16 token cache: write-through `CachedTokenStorage`; a second read does not touch the store.
- ✓ Stale TOKEN_INVALID: the session ends only if the failed token is still the stored one. A late 401 for an old token is replayed and the new session survives.
- ✓ 002 #10 / log follow-up 4: Postgres runs terse in compose. A container-log assertion checks it, with a default-verbosity negative control, plus a README note.
- ✓ Log follow-up 1: `dio_logging_test` captures the production `debugPrint` branch, with a token and a password in the request.
- ✓ Log follow-up 2:
  - **Sink:** dio's `LogInterceptor.onError` logs `'$err'`, and `DioException.toString` embeds `ServerException.toString`, which included the message.
  - **Fix:** the line is now `ServerException(statusCode: 401, code: INVALID_CREDENTIALS)` only.
- ✓ Log follow-up 3: login and Home error flows run under capture (no tokens, passwords, emails or titles). In the negative control, logging the sentinel makes the assertion fail.
- ✓ Log follow-up 5: `captureErrors()` wraps `FlutterError.onError`, `PlatformDispatcher.onError` and `debugPrint`. `ErrorReporting.install()` logs only the type, status and code.
- DEFER: #1-9 to release prep and stage 8; #11-15 to stage 8 hardening (unrelated); #17 and #18 to the polish pass; #19 is a human check; #20 is stage 8; #21 is `/improve`.

### Acceptance Criteria Status
- ✓ 1 Gate: owner approved Phase A before Home.
- ✓ 2 Empty state: "New chat" creates at the top.
- ✓ 3 Paging: `hasNext`; 400 for size 51 or 0 and page -1.
- ✓ 4 Titles: 100 code points accepted, 101 or a control character rejected; PATCH bumps `updated_at`.
- ✓ 5 Cross-user: 404 that looks like a random id; malformed id gives 400; no token gives 401 (`evidence/e2e-curl.txt`).
- ✓ 6 Delete: always confirmed (swipe, menu, semantics); a second DELETE gives 404.
- ✓ 7 States, §4A pagination, inline rename validation.
- ✓ 8 Feedback: `AppToast` only, tokens only.
- ✓ 9 Layout: compact and expanded, 48 dp, AA, 200% text, reduced motion, semantics.
- ✓ 10 Tap toast: documented.
- ✓ 12 Carry-forward rows: done above.
- ⏳ 11 Visual loop: pending. Screenshots and the 6 answers are in [evidence/README.md](evidence/README.md).
- ◐ 13 Tests: local suites and the end-to-end check pass; CI has not run.

### Test output (last lines)
```
backend ./mvnw -B verify (maven:3.9-eclipse-temurin-21)
[INFO] Tests run: 165, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
[INFO] Total time:  01:03 min
dart format: Formatted 133 files (0 changed) | flutter analyze: No issues found! (ran in 3.6s)
00:22 +358: .../home_screen_test.dart: every Home text is plain: no exclamation marks
00:22 +359: All tests passed!
```

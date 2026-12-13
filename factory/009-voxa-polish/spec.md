# Spec 009: Tests, CI, README, polish (final development stage)

Source: `docs/voxa-spec.md` "Build order" 9, "DevOps & docs", "Acceptance criteria", "Mobile - screens" (tests line); carry-forward lists in `factory/00[1-6]*/decision.md`, `factory/backlog.md`. Release: no. UI job: yes (small). `mobile/DESIGN_SYSTEM.md` is NOT edited; proposals go in build.md.

## User story
As the owner, I want the finished app audited against the project spec, with docs, CI and tests that prove it, so the release job starts from a verified baseline.

## Dependencies and stop conditions
- Builder starts only after jobs 007 and 008 are merged to main (rebase first). If either is not merged, stop. Their final behaviour (images, `/assist`, Gallery, usage, rate limits, account deletion, Profile) is audited as merged, not as specced.
- Preflight (retro lesson): check Docker and the emulator before building; record unavailable items as owner-visible OPEN in build.md, never as "environment limit" carry-forward.
- Rule: a reviewer-raised item already carried once is fixed in this job or listed in AC 18 with a reason.

## Acceptance criteria

### A. Spec acceptance-criteria audit (evidence required)
1. build.md has a table, one row per bullet of `docs/voxa-spec.md` "Acceptance criteria" (7 rows) plus each "Mobile - screens" item 1-6, with PASS/FAIL and evidence (command output, test name, or screenshot path). Any FAIL is fixed in this job or escalated.
2. `docker compose up -d --build` from a clean clone with only `cp .env.example .env` starts backend + DB healthy; `GET /api/v1/health` returns UP. Output pasted.
3. With `IMAGE_GENERATION_ENABLED=false` and the real chat path, chat, streaming and voice flows work end to end (or against `dev-fake-ai` if no key is available; say which).
4. No `GEMINI_API_KEY`, key-shaped string (`AIza`) or `generativelanguage.googleapis.com` in `mobile/` and none in git history (`git log -S` / `git grep` over all revisions, output pasted).
5. Every route in the backend controllers appears in Swagger (`/v3/api-docs`) and in `docs/openapi.yaml`.

### B. openapi.yaml sync
6. A backend test (`OpenApiSyncTest`, Testcontainers or `@SpringBootTest` with the existing base) loads `/v3/api-docs` and compares it with `docs/openapi.yaml` after normalising (parsed YAML/JSON trees, server URL and key order ignored). It fails with a readable diff on drift.
7. `docs/openapi.yaml` is regenerated to include stages 7 and 8 endpoints; documented error codes include `DAILY_LIMIT_REACHED`, `IMAGE_GENERATION_DISABLED`, `IMAGE_NOT_FOUND`. The test has a negative control (a mutated copy fails).
8. The regeneration command is documented in the README "Running tests" section.

### C. README (per "DevOps & docs")
9. README contains: overview and features; Mermaid architecture (Flutter -> Spring -> Gemini / Postgres, plus uploads volume); setup steps; env vars table matching `.env.example` and `application.yml` (every variable, default, required/optional, no real values); free Gemini key from Google AI Studio; enabling images (billing required, flag, model variable); API summary table; Screenshots; "Security decisions" (server-side key, JWT access/refresh rotation and reuse detection, rate limiting and lockout, no content in logs).
10. Stage status table shows stages 1-9 Done (9 only when this job merges; wording agreed with orchestrator). "Pending before release" is updated: items done here removed, remaining listed (AC 19).
11. `docs/screenshots/` holds at most 6 JPEGs, each under 250 KB, captured from the real app (light and dark, one at 200% text allowed), covering login, home, assistant (streaming or voice), gallery, profile. README references only files that exist (a CI check, AC 13).

### D. CI
12. `.github/workflows/ci.yml` adds, without a new runner job where avoidable: (a) a grep gate failing the build if `mobile/` contains `GEMINI_API_KEY`, `AIza[0-9A-Za-z_-]{20,}` or `generativelanguage` (excluding lockfiles and the gate's own pattern file); (b) `flutter analyze --fatal-infos` if it is clean locally, else keep `flutter analyze` and list the infos; (c) a README link check that every `docs/screenshots/*` path referenced exists. Backend test run already covers AC 6.
13. Caching stays as is (maven, flutter, gradle). No step added that raises CI time by more than about 1 minute; record before/after durations from `gh run view`. Actions stay at current pins. CI is green on the pushed head (orchestrator verifies).
14. Negative control for the grep gate: a throwaway commit or local run with a planted key string shows it fails (output pasted, planted change not committed).

### E. Code-level carry-forward (each ticked in build.md with file:line, or moved to AC 18)
15. Backend: (a) shared timer-thread lock (006): blocking work off the shared timer thread, with a test; (b) stale-session `TOKEN_INVALID` race and stale-token retry after re-login (002/003 Security LOW 1, `auth_interceptor.dart`): test with a concurrent refresh; (c) Postgres `log_error_verbosity=terse` set in `docker-compose.yml` and the Testcontainers base, with the `DETAIL: Key (` line asserted absent; (d) `org.apache.coyote.http11` pinned to INFO (004 LOW) if 007/008 did not; (e) `ChatLoggingIntegrationTest` stub server stopped in `@AfterAll` and static state reset.
16. Mobile logic: (a) in-memory cache in front of secure-storage token reads (refresh still writes through; existing `cached_token_storage` reviewed first, add only what is missing) with tests; (b) log-capture test through `debugPrint` for error paths with a negative control (sentinel in a request body never appears); (c) `_input.addListener(setState)` in the assistant scoped to the composer (004 perf).
17. Mobile UI (visual loop, light/dark/200% screenshots, reviewer-ui >= 85): stream countdown text meets 4.5:1 contrast; stream caret placement correct at 200% text; Home New-chat FAB no longer hides last rows (bottom padding); Retry/Discard hit areas >= 48 dp; rename error announced politely; SubmitButton moved to AppButton on Login/Register; Home grouped entries memoised. Contrast change is asserted in `app_palette_contrast_test.dart`.
18. A "Deferred" list in build.md and the decision names every remaining 001-008 carry-forward item with a reason. Expected deferrals: offset to keyset paging for conversations (needs API change, own job), idempotency key for lost-response retries (design decision), refresh-token purge job and per-user revoke race (database design), Play/App Store knowledge-file updates (improve queue), DESIGN_SYSTEM.md proposals (owner approval), Gboard-banner screenshot recaptures, OFL font rule (improve queue).

### F. Release-prep (safe config only)
19. Done here: (a) Android auto-backup exclusion: `android:allowBackup="false"` or `dataExtractionRules`/`fullBackupContent` excluding the flutter_secure_storage shared prefs, verified in the merged debug manifest (`aapt`/`flutter build apk --debug` output); (b) iOS deployment target 15.0 in `project.pbxproj` (all configs) and Podfile `platform :ios, '15.0'`; (c) `mobile/ios/Runner/PrivacyInfo.xcprivacy` skeleton: tracking false, no tracking domains, collected types for email, name, user content, audio (linked, app functionality, not tracking), `UserDefaults`/required-reason API entry only if `grep` of plugins shows use, referenced in the Xcode project resources. Validate as well-formed plist (`plutil -lint` or an XML parse test). Content is a skeleton; the release job audits it on a Mac.
20. Deferred to release job (reasons): in-app "Report this reply" (needs a backend report endpoint or moderation channel, a table, a policy decision on where reports go; too large and policy-bound for a polish job); first-use Gemini consent screen (needs backend refusal without consent, persisted consent per user, privacy-policy wording; store-compliance R2); privacy policy and account-deletion web URL, Data safety / App Privacy / content-rating forms, UGC moderation stance, demo account, upload-key signing, HTTPS and explicit `prod` profile, merged release manifest check, target API check, CocoaPods and physical-device checks, `permission_handler` re-check. All remain in README "Pending before release" and `backlog.md`.

### G. Tests (spec: repositories/providers unit tests, widget tests for login and assistant)
21. Gap audit in build.md lists, per mobile repository and provider and per backend service, the test file covering it; every uncovered one gets a test. At minimum present: repository tests for auth, conversations, chat, usage, images; provider tests for session, feature flags, usage; widget tests for login, register, assistant (text send, streaming bubble, error + retry, image bubble, limit-reached state), gallery, profile.
22. Backend: the Testcontainers auth + chat flow test with a mocked `AiProvider` exists and passes; Gemini request/response mapping has JSON-fixture unit tests (already `GeminiMapperTest`, add image and classification fixtures if 007 lacks them).

### H. Gates
23. Final commands, with real output in build.md: `cd backend && ./mvnw -B verify` (or the JDK 21 docker form in CLAUDE.md), `cd mobile && dart format --output=none --set-exit-if-changed lib test && flutter analyze && flutter test`. All green; counts reported against the pre-job baseline (no test deleted or skipped to pass).
24. Log hygiene re-check: after the full run, backend container logs, Maven output and `flutter test` output contain 0 hits for planted sentinels, `eyJ`, `Bearer `, `AIza`.

## Technical considerations
- No new runtime dependencies without a reason in build.md. The only backend test dependency allowed is a YAML parser already on the classpath (Jackson YAML via springdoc) .
- README edits and config files are builder-written like any source; no secrets in docs. `.env` is never read or committed.
- Contrast and layout changes use existing tokens only; a needed new token goes into build.md as a DESIGN_SYSTEM.md proposal.
- Keep the job to one round: if an item in E turns out to need an API or schema change, move it to AC 18 rather than expanding scope.

## Out of scope
New features, new endpoints, DB migrations, release signing, store forms, release tagging, DESIGN_SYSTEM.md edits, Swagger auth UI click-through (note as owner step), knowledge-file edits.

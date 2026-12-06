DECISION: APPROVE

# Decision: 002-voxa-auth (Voxa stage 2, Authentication), Flutter factory

## Summary
All 7 round-2 reviews are PASS, including store-compliance, which can block APPROVE in this factory. The 2 round-1 CHANGES were resolved in round 2: database D1 (`logServerErrorDetail: false` plus `DuplicateEmailIntegrationTest` with a negative control) and UI U1-U5. Every request.md acceptance criterion has concrete evidence: test output, curl transcripts with DB rows, emulator screenshots, and green CI. All carry-forward items from job 001 are ticked in build.md with file:line pointers. I spot-checked 4.1-4.4 in the source, and they match. Round 2 was the last allowed round, and nothing blocking is left.

## Branch status (checked by the approver, read-only)
- `factory/002-voxa-auth` is **0 behind** and 22 ahead of `main` (`git rev-list --left-right --count main...factory/002-voxa-auth`). It fast-forwards cleanly.
- `origin/factory/002-voxa-auth` = `fa59517`. The local head is `23d908f`. Commits after `fa59517` (`23d908f`) touch only `factory/` files (round-2 reviews, `backlog.md`, `board.json`), checked with `git diff --stat fa59517..HEAD`. Commits after `8697fe9` add only `factory/` files as well (build.md, r2 screenshots).
- GitHub CI run **47667977764** on `fa59517c36e2cb70a3bc75e6e605ca18b1b1a814`: conclusion `success`. Both jobs passed: "Backend (mvnw verify)" and "Mobile (format, analyze, test)". I confirmed this myself with `gh run view`.
- Merge note (round-1 code review): commit `7f2cbe4` does not compile on its own; it needs the adjacent `230f77c`. Every pushed head from `230f77c` on is green. Squash, or keep the history as is. The two commits are already adjacent.

## Acceptance criteria checklist

| AC | Met | Evidence |
|---|---|---|
| **1** Register → login → /me → refresh → logout work through Swagger and the app | YES (Swagger UI click deferred, see below) | **API:** curl transcript on local compose (build.md "End-to-end evidence" §2-3): 201 register, 409 EMAIL_TAKEN for any letter case, 200 login, identical INVALID_CREDENTIALS for a wrong password and an unknown email, 200 /me, 200 refresh with rotation, 204 logout twice, 401 refresh after logout. **Tests:** `AuthControllerTest` (23), `MeControllerTest` (7), `AuthFlowIntegrationTest` (3, real Postgres), run locally and in CI. **Swagger document:** `docs/openapi.yaml:321-325` defines `bearerAuth` (http/bearer/JWT), and `:164-165` puts `security: bearerAuth` on `/api/v1/me` only. `AuthFlowIntegrationTest` asserts `/v3/api-docs` is public and includes `bearerAuth`. `/swagger-ui.html` → 302 and `/v3/api-docs` → 200 anonymously. **App:** emulator flow, screenshots `evidence/01`-`09` and `r2-01`-`r2-03` (register → Home → relaunch → Home → Log out → Login → log in → Home), with the logout row `revoked = t` in the DB. |
| **2** Expired access token refreshed silently; reused refresh token rejected and kills the session | YES | curl with `JWT_ACCESS_TOKEN_TTL=PT5S` gives TOKEN_EXPIRED + `WWW-Authenticate`, then refresh, then 200 (build.md §3). Emulator with PT30S: relaunch after expiry lands on Home, DB rows 7→8 rotated (`evidence/05`). curl replay of R1 gives TOKEN_INVALID, and R2 is revoked too (DB rows all `t`, WARN logs the user id only). The app's token (row 8) was revoked by reuse detection, and the app landed on Login with the "session has ended" banner (`evidence/06`). Tests: `RefreshTokenServiceTest`, `auth_interceptor_test` (3 concurrent 401s → 1 refresh; refresh rejected → clear tokens and emit 1 event). |
| **3** Required tests | YES | Service unit tests for rotation and reuse: `RefreshTokenServiceTest` (10). `@WebMvcTest` for every auth endpoint including error codes: `AuthControllerTest` (23), `MeControllerTest` (7). Testcontainers full-flow test: `AuthFlowIntegrationTest` (3), plus `SchemaMigrationIntegrationTest` (8) and `DuplicateEmailIntegrationTest` (2). Flutter interceptor single-flight: `auth_interceptor_test` (13 cases). Widget tests: `login_screen_test`, `register_screen_test` (validation and error display). Totals: backend 133, mobile 122. |
| **4** Carry-forward items 1-4 done and ticked in build.md | YES | build.md "Carry-forward checklist", all `[x]` (4.1-4.6). Approver spot-checks: **4.1** `mobile/lib/data/api/dio_factory.dart` `_addDebugLogger` returns early unless `kDebugMode` and has headers and bodies off; `dio_logging_test.dart`. **4.2** `JwtProperties.java` is `@Validated @ValidJwtProperties`, `@NotBlank`, `MIN_SECRET_BYTES = 32`; `DatabaseProperties` validator; prod refuses the placeholder (build.md §5, exit 1, secret never printed). **4.3** `splash_view_model.dart` uses `AsyncValue.guard` in `build` and `retry`; test with `StateError('boom')`. **4.4** `PostgresIntegrationTestBase` uses `postgres:16-alpine` with `@ServiceConnection` and no `disabledWithoutDocker`; it ran locally and in CI. Items 5 and 6 (timestamptz/UTC, named constraints, forward-only migrations, same image everywhere, leaf property path) are also ticked. |
| **5** `./mvnw test`, `flutter analyze`, `flutter test` pass locally and in GitHub CI | YES | Local backend: `./mvnw -B test` in `maven:3.9-eclipse-temurin-21` with the Docker socket mounted: 133/0/0/0, BUILD SUCCESS (build.md "Commands (round 2)"). Local mobile at `754945b` (the last mobile change): format 0 changed, analyze "No issues found!", `+122: All tests passed!`. CI run 47667977764 on `fa59517`: both jobs passed (approver-verified). The earlier run 47667223055 on `8697fe9` reported 133 backend and 122 mobile tests. |
| **6** Store compliance: account deletion recorded as pending; no passwords or tokens logged | YES | `README.md` "Pending before release" (account deletion, privacy declarations, demo account, release signing, HTTPS); build.md "Pending / Deferred". Log hygiene (build.md §6): 0 hits for tokens, passwords, `eyJ`, `Bearer `, JWT secret and test email in backend container logs, Maven output, CI log, `flutter test` output and device logcat. Round 2 also removed emails and hashes from constraint-violation logs (D1). store-compliance round 2: PASS. No new permissions (INTERNET only), cleartext only in the debug manifest, tokens only in `flutter_secure_storage`. |

### On the UNVERIFIED step: Swagger UI "Authorize" click
build.md 1k/1s says the manual browser "Authorize" click was not done. I judge the existing evidence sufficient for AC1 "through Swagger", for these reasons:
- The Swagger UI is a same-origin renderer of `/v3/api-docs`. That document is verified live, and it was exported byte-for-byte to `docs/openapi.yaml`. It has the correct `bearerAuth` scheme and `/me`-only security. An integration test asserts it is public and includes `bearerAuth`.
- "Authorize" only adds `Authorization: Bearer <token>` to the same requests the curl transcript already makes against the same running stack.
- `SecurityConfig.java:31-32,57` permits `/swagger-ui/**`, `/swagger-ui.html` and `/v3/api-docs/**`. `:46` disables CSRF, so Swagger "Try it out" POSTs are not blocked. Same-origin means no CORS dependency.
- The spec itself marks the step-4 screenshot as optional (spec §7.4).

The residual risk is cosmetic, for example a UI asset not loading after the 302. The click-through is carried forward below so a human or the next job can confirm it in about a minute.

## Carry-forward to next job
Release blockers (store / security; none blocks this stage):
1. **In-app account deletion** (App Store + Play, plus the Play web deletion-request link), proposed for stage 8 (`DELETE /api/v1/me`, FK cascade). This is a hard release blocker.
2. **Privacy policy** and the Play Data safety / App Store App Privacy declarations (email and display name are collected).
3. **App Review demo account**. Credentials go in the store submission notes only, never in the repo.
4. **Release signing** with an upload key (Play App Signing). Release builds currently use the debug key (`mobile/android/app/build.gradle.kts:32`).
5. **HTTPS for release builds**, and an explicit `SPRING_PROFILES_ACTIVE=prod` (the default `dev` profile accepts the placeholder secret with a WARN).
6. **iOS deployment target 15.0**: commit it from the first macOS build (`project.pbxproj` is still 13.0; store O1).
7. **iOS privacy manifest**: add the app-level `ios/Runner/PrivacyInfo.xcprivacy` to README "Pending before release" (store O4; currently missing from README).
8. **Android auto-backup exclusion** rules for flutter_secure_storage data (security INFO-4). This also affects the Data safety answers.
9. **Fresh release merged-manifest check** (`flutter build appbundle --release`) before the first store upload. Expect only INTERNET plus AndroidX `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (store O2).

Database / backend:

10. **Postgres server `log_error_verbosity=terse`**. The server log still prints `DETAIL: Key (lower(email))=(...)`. Close this before any shared or managed DB logging (database obs 3, security).
11. **Refresh-token purge job + `expires_at` index**: batched cleanup of expired and revoked rows, with a partial index (database obs 4, performance note 3; README pending).
12. **Per-user revoke race**: revoke-all can miss a token rotated in the same milliseconds. Serialize per user if it matters (database obs 1).
13. **Register runs as two transactions** (existence check + insert). Acceptable today because the unique index and the EMAIL_TAKEN mapping cover the race. Revisit together with item 12 (database obs 2).
14. Also from the database review: pin the Postgres minor version or digest, and define a backup/restore strategy before deployment.
15. **BCrypt(12) re-measure** on the deploy host. The comments say about 0.25 s, but about 0.5 s was measured locally (performance note 2).

Mobile:

16. **In-memory cache in front of secure storage** for tokens, from stage 3 on (performance note 1, `auth_interceptor.dart:49`).
17. **APK size baseline** (`flutter build apk --analyze-size`) (performance note 3).
18. UX deferrals: keep fields read-only rather than disabled while loading; clear the login banner when a field is edited; `go` vs `push` between Login and Register (system Back from Register exits the app). Optional UI notes: `keyboardDismissBehavior` and scroll-to-first-error in `AuthFormLayout`; dark-theme screenshots of the outlined fields.

Verification:

19. **Swagger UI click-through**: open `/swagger-ui.html`, Authorize with an access token, `GET /api/v1/me` → 200 (spec §7.4 step 4; screenshot optional).
20. Rate limiting, brute-force protection and login lockout remain scheduled for stage 8, as in the spec.
21. Store knowledge base: the round-1 store flags (stale target-API rule, account-deletion wording, and others) are queued at `factory/backlog.md:9-10` for `/improve`.

## Next Steps
The orchestrator merges `factory/002-voxa-auth` into `main` (fast-forward possible; squash optional, see the merge note above), then runs the retro curator and closes the job.

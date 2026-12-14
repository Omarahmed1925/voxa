# Spec 010: Voxa release job (store readiness)

Source: `request.md`, `factory/backlog.md` "Release job", `docs/voxa-spec.md`, `knowledge/store-*.md`, spec 009 AC 19-20. Release: yes (all reviewers on opus, full diff since root, reviewer-ui >= 90). UI job: yes. Tag `release-YYYY-MM-DD` on merge (orchestrator).

## User story
As the owner, I want the code, config and docs ready for Play and App Store submission, so only owner-side steps (keys, consoles, hosting) remain.

## Stop conditions and constraints
- Builder starts only after 009 is merged to main (rebase, read 009 `build.md` "Deferred"). Not merged: stop. Do not redo 009 AC 19 (backup exclusion, iOS 15.0, privacy manifest skeleton); verify "present and correct on main" and fix only gaps.
- Preflight: Docker and emulator available; if not, record OPEN in build.md, do not substitute.
- No Gemini key or `generativelanguage` in `mobile/`; no message/prompt/image content or tokens in logs; no `DESIGN_SYSTEM.md` edits (proposals in build.md); never commit `key.properties`, keystores, `.env`, real credentials. New migration is `V10__*.sql` (after 009's V9; check numbering on main).
- Real-path rule: backend behaviour is verified with real HTTP against Testcontainers Postgres (no mocked repositories); UI changes are captured light, dark and 200% text on the emulator (visual loop, max 4 iterations).

## Acceptance criteria

### A. Report action (Play AI-generated content policy)
1. `V10` adds `content_reports` (id, user_id FK ON DELETE CASCADE, message_id or image_id nullable FK ON DELETE SET NULL, kind, reason enum, optional note <= 500 chars, created_at, status default `OPEN`). Verified: migration test on Testcontainers.
2. `POST /api/v1/messages/{id}/report` and `POST /api/v1/images/{id}/report` (owner only) return 201; another user's or unknown id gives the existing 404 shape; invalid reason gives 400 `VALIDATION_ERROR`; a repeat report by the same user for the same target is idempotent (200, one row). Verified: HTTP integration tests incl. cross-user case.
3. Rate-limited like other write endpoints; documented in `docs/openapi.yaml` (009's `OpenApiSyncTest` passes). Report rows store a snapshot reference, not content, in logs: a sentinel in the note never appears in captured logs (negative control).
4. Account deletion removes the user's reports (test).
5. Mobile: a "Report" action on assistant reply bubbles and gallery/generated images (overflow menu or long press, 48 dp target, semantics label), reason sheet, `AppToast` confirmation, error state with retry. Verified: widget tests (success, error, duplicate) and screenshots light/dark/200%.

### B. First-use consent (Apple 5.1.2(i))
6. `V10` also adds `users.ai_consent_at` (nullable timestamp) and `ai_consent_version`. `GET /api/v1/me` exposes `aiConsent` boolean; `POST /api/v1/me/ai-consent` records it (idempotent). Verified: HTTP tests.
7. Chat, `/assist`, streaming and image endpoints return 403 `AI_CONSENT_REQUIRED` without consent; no Gemini call is made (stub provider asserts zero invocations). Voice transcripts use the chat path so are covered. Existing test fixtures grant consent explicitly.
8. Mobile consent screen shown before the first chat/voice/image request when `aiConsent` is false: names Google Gemini, lists what is sent (typed or transcribed text, images you request, conversation context; voice audio is processed on device), links to the privacy policy, "Agree" and "Not now" (leaves the app usable for Profile, delete account, sign out). Verified: widget tests (blocked until agree, decline path, 403 fallback routes to consent) and screenshots light/dark/200%.

### C. iOS
9. After 009: `IPHONEOS_DEPLOYMENT_TARGET = 15.0` in all configs, Podfile `platform :ios, '15.0'`. Verified: grep output.
10. `PrivacyInfo.xcprivacy` is complete: collected data types match `docs/store-listing.md` (AC 17); required-reason API entries justified per plugin by grepping each plugin's own `PrivacyInfo.xcprivacy`/sources in the pub cache (app, shared_preferences, flutter_secure_storage, cached_network_image/flutter_cache_manager, path_provider, permission_handler, speech_to_text, flutter_tts, others in `pubspec.lock`); a table in build.md lists each plugin and its result. Verified: XML-parse test of the plist plus the table. Mac validation is owner-only.
11. `Info.plist` has non-empty microphone and speech-recognition usage strings naming the feature (present now; verify) and no unused usage keys. `flutter_tts` pod readiness is documented from its podspec (min iOS, Swift version); real `pod install` is owner-only if no Mac.

### D. Android
12. Merged release manifest (`flutter build apk --release` or `processReleaseManifest`) has `allowBackup="false"` or data-extraction rules excluding secure-storage prefs (009), `targetSdk` per the current official Play requirement (cite URL and date in build.md; currently 36, confirm), and `usesCleartextTraffic` false in release (debug may allow `10.0.2.2` HTTP only via the debug manifest).
13. `build.gradle.kts` release type reads `key.properties` when present (`storeFile`, `storePassword`, `keyAlias`, `keyPassword`), falls back to debug signing only when absent with a clear Gradle warning and never for `bundleRelease` in CI; `key.properties` and `*.jks` are in `.gitignore` (verified by `git check-ignore`); `docs/release.md` documents generating the upload key and building `flutter build appbundle`. R8/minify decision stated; if enabled, smoke-tested on the emulator.
14. `permission_handler` and `speech_to_text` versions re-checked against pub.dev changelogs for current-SDK compatibility; result in build.md; bump only with a green test run.

### E. Release-manifest check
15. A script `tool/check_manifest.(sh|dart)` plus CI step: Android merged release manifest permissions equal exactly {INTERNET, RECORD_AUDIO} (plus any plugin-required, each justified in an allowlist file), and iOS `Info.plist` usage keys equal exactly microphone and speech recognition. Negative control: adding a bogus permission in a throwaway run makes it fail (output pasted).

### F. Privacy policy, deletion page, store listing
16. `docs/privacy-policy.md` and the `/account-deletion` page (`AccountDeletionPageController`) agree on: data collected (email, name, messages, generated images, usage counts; voice audio handled on device), Gemini as processor, consent, reports, retention (30-day email deletion path, size-limited logs, database backup retention stated with the real figure or "set by the host, see owner list"), in-app deletion path, `VOXA_SUPPORT_EMAIL`. Verified: a test fetches `/account-deletion` over HTTP and asserts required phrases also present in the md file; contact comes from config, no hard-coded address.
17. `docs/store-listing.md` contains: Play Data safety answers and Apple App Privacy answers, each row tagged with the code location it derives from; content-rating answers (generative AI, user-generated AI output, no social features); UGC/moderation stance (report action, `content_reports` review process, owner reviews OPEN reports, removal within a stated time); App Review notes with a demo-account procedure (create via register, no credentials in git); store descriptions and category. Reviewed by the store-compliance reviewer against `knowledge/store-*.md`.

### G. Remaining 009 deferrals
18. Each item in 009 AC 20 and build.md "Deferred to release job" is closed in this build.md table (CLOSED with evidence, OWNER-ONLY, or DEFERRED with reason). Includes explicit `prod` profile (swagger/dev-fake-ai off, HTTPS-only external URL documented, `docker-compose` prod notes) and README "Pending before release" updated to the owner list only.

### H. Gates
19. `./mvnw -B verify` (JDK 21 docker form allowed) and `cd mobile && dart format --output=none --set-exit-if-changed lib test && flutter analyze && flutter test` pass with real output in build.md; test counts above the 009 baseline; none skipped. Log-hygiene grep (sentinels, `eyJ`, `Bearer `, `AIza`) shows 0 hits. reviewer-ui >= 90 on the new screens.

## Technical considerations
- Reports and consent live in the existing package layout (`com.omar.voxa.report`, `user`); controllers thin, services transactional, DTO validation, ownership checks in queries.
- Consent gate is a single service check shared by all AI entry points, not per-controller copies.
- Mobile uses existing tokens and widgets (`AppButton`, `AppToast`, bottom sheet pattern); new token needs go to build.md as proposals.
- Consent text is versioned so a later change can re-prompt.

## Owner-only (not built; list as checklist in build.md)
- [ ] Generate upload keystore, create `key.properties`, enrol in Play App Signing
- [ ] Play Console: Data safety, content rating, target audience, AI-content declaration, account-deletion URL, store listing
- [ ] App Store Connect: App Privacy, age rating, review notes and demo account, Xcode signing, `pod install` and privacy-report on a Mac
- [ ] Host with HTTPS, public URLs for privacy policy and `/account-deletion`
- [ ] Production `VOXA_SUPPORT_EMAIL`, `JWT` secret, Gemini key, backup retention figure
- [ ] Physical-device check of speech recognition and spoken replies (Android and iOS)
- [ ] Approve DESIGN_SYSTEM.md proposals; moderation process commitment for OPEN reports

## Out of scope
Admin moderation UI, automated content filtering, push notifications, Sign in with Apple, analytics or ads SDKs, store submission, signing keys, DESIGN_SYSTEM.md edits, new AI features.

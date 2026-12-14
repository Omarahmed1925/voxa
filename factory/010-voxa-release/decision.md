DECISION: APPROVE

## APPROVE: 010-voxa-release (first Voxa release)
Branch `factory/010-voxa-release` is 16 ahead and 0 behind `main` (`git rev-list --left-right --count main...HEAD` = `0 16`; main is an ancestor). Release diff base is root df780eb because no `release-*` tag exists yet. All reviewers ran on opus.

### Criteria and evidence
- AC 1-19 are ticked in build.md with test names. A (reports): `ReportIntegrationTest`, `SchemaMigrationIntegrationTest`, `report_test.dart`. B (consent): `AiConsentGateIntegrationTest` with zero provider calls, `ai_consent_screen_test.dart`. C/D/E: `release_config_test`, merged release manifest (targetSdk 36, cleartext false), `check_manifest.dart` negative control. F: `/privacy` and `/account-deletion` fetched over HTTP, with shared phrases pinned to the md. G: 009 carry-forward table. H: gates below.
- Reviews: round 1 had 6 PASS and store-compliance CHANGES (in-app privacy link, release URL guard, Gemini free-tier disclosure). Round 2 closed all three, and store-compliance now PASSes with file:line evidence. Round 2 is PASS for code, security, UX, UI (92/100, above the release threshold of 90) and store-compliance. Database and performance carried over; the round-2 diff evidence confirms no schema, query or perf-relevant code changed.
- Gates were re-run fresh by the orchestrator on the round-2 head. Backend `./mvnw -B verify`: Tests run 448, Failures 0, Errors 0, Skipped 0, BUILD SUCCESS, OpenApiSyncTest included. Mobile: dart format clean, `flutter analyze --fatal-infos` reports no issues, `flutter test` 776 passed. Both counts are above the 009 baseline (433 / 708). Log-hygiene grep: 0 app hits.
- Real-Gemini smoke: the consent gate works (403, then 200). Real replies were not obtained because the owner's `.env` has GEMINI_CHAT_MODEL as a TODO. This is a configuration item, not a code defect: the stub-provider paths are fully tested. It is an owner action below.
- Builder deviations are reasonable and conservative. They are listed for owner confirmation and do not block.

## Owner actions before store submission
- [ ] Generate the upload keystore and `key.properties`, then enrol in Play App Signing
- [ ] Play Console: Data safety, content rating, target audience, AI-content declaration, account-deletion URL, store listing
- [ ] App Store Connect: App Privacy, age rating, review notes and demo account. On a Mac: `pod install`, Xcode signing, Xcode privacy report (incl. SystemBootTime/DiskSpace)
- [ ] HTTPS hosting with `SPRING_PROFILES_ACTIVE=prod` and 8080 bound to 127.0.0.1 behind the proxy. Set `AUTH_TRUSTED_PROXY_HEADER` only if the proxy is the only way in. Make `/privacy` and `/account-deletion` public
- [ ] Put the backup retention figure into all 3 texts (privacy-policy.md, /privacy, /account-deletion)
- [ ] Production VOXA_SUPPORT_EMAIL and JWT_SECRET
- [ ] Use a PAID-tier Gemini key. If you claim the service-provider exemption, change the Data safety "shared" answer and the free-tier sentence together
- [ ] Set a valid GEMINI_CHAT_MODEL, then rerun the real-Gemini smoke check (chat and stream replies, logs AIza/key=/prompt = 0)
- [ ] Build with https `--dart-define` API_BASE_URL and PRIVACY_POLICY_URL, then run `check_manifest.dart` with the URL flags (release.md step 3)
- [ ] Check speech recognition and TTS on physical Android and iOS devices
- [ ] Confirm the deviations: (1) speech goes to the phone's speech service, not "on device"; (2) Gemini is declared "shared" in Data safety; (3) OPEN reports are reviewed within 7 days (moderation commitment); (4) the consent gate runs before validation and ownership checks
- [ ] Approve or reject the DESIGN_SYSTEM.md proposals from jobs 006-010 (010: bottom sheet, "Reported" hidden state, report affordance, consent pattern; plus 009's four)
- [ ] Accept the residual throttle risk (009, owner-only)

## Follow-ups after release (non-blocking LOWs)
- Mobile: system back while "Agree" is in flight shows the "declined" toast (`ai_consent_screen.dart:100`). The consent view model skips `setAuthenticated` if disposed mid-request. `release_config_error_app` reads Theme above its MaterialApp and has no app theme; it also needs a user line ("update from the store"). There is no widget test that the note counter renders runes (`7/500`)
- UI/UX: gallery report is reachable only by long press. App-bar titles do not scale at 200%. Register footer spacing at 200% needs `AppSpacing.sm` above the privacy link, which also competes with "Log in". The consent toast overlaps the "Today" header. The Profile privacy row spacing needs a Legal group. Login CTA crowding at 200%. No scrolled-under divider on consent. Consent list icons do not scale. Splash spinner needs tokens and reduced motion. Single hidden gallery tile leaves an empty field
- CI: pass `--api-base-url/--privacy-policy-url` to `check_manifest.dart` in a store-build workflow (ci.yml:91). Measure CI duration
- Backend/DB: make the Hikari pool configurable via env (`DB_POOL_SIZE`, connection-timeout) and document it next to Postgres max_connections. Add an index on content_reports `(user_id, created_at)` if volume grows. Add content_reports to the AccountDeletionService Javadoc. Orphaned (SET NULL) reports: exclude them in the moderation query. Fold the consent check into the ActiveUserCheck read. Remove the 2-arg `contextWindow` overload. Rename the static `PrivacyPolicyPageController.page` to `render`. Document or restrict `CancelAllFuture.get/isDone`
- Carried deferrals from 009: ix_usage_counters_day, rememberSuccess transaction, login statement folding, deleteExpired index, keyset paging, token purge, sign-up abuse controls
- /improve (store knowledge): store-google-play.md:10 says target API 34 but 36 is current. Add rules for the in-app privacy link, Gemini API tier disclosure, Apple 5.1.2(i) AI disclosure, the Play AI-content report flow, export compliance, and the release-URL https guard. Re-verify store rules by 2027-01-04

### Next steps
The orchestrator merges to main, tags `release-YYYY-MM-DD`, and runs the retro: this job had a rework round. Store submission stays blocked on the owner list above.

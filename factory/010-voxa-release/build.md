## Job 010 build (release, round 1): branch factory/010-voxa-release, commits b9f4be7..515b78f (7)
Backend `report/`, `consent/`, `user/AiConsentService`, V10, `legal/` (+/privacy), ChatService context filter, prod profile; mobile `presentation/report/`, `ai_consent_screen.dart`, router gate, gallery/viewer/chat report, `tool/check_manifest.dart`; iOS/Android config; docs `privacy-policy.md`, `store-listing.md`, `release.md`, README; CI manifest step. UI notes: [evidence/README.md](evidence/README.md).

### Acceptance criteria
| AC | Status | Evidence |
|---|---|---|
| 1 V10 table | ✓ | `SchemaMigrationIntegrationTest.v10AddsConsentColumnsAndContentReports` (Testcontainers) |
| 2 report endpoints | ✓ | `ReportIntegrationTest`: 201/200 idempotent one row, cross-user/unknown/user-role 404, bad reason 400 |
| 3 limit, OpenAPI, log | ✓ | 20/h cap 429+Retry-After; `OpenApiSyncTest`; note sentinel absent from app logs (negative control) |
| 4 deletion removes reports | ✓ | `ReportIntegrationTest` account deletion case (FK CASCADE) |
| 5 mobile report | ✓ | `report_test.dart` (success, error+retry, duplicate, 429, hidden+Show, 48dp, sheet overflow 320/1280 x1/x2 light/dark), gallery tests; shots |
| 6 consent API | ✓ | `/me` `aiConsent`, `POST /me/ai-consent` idempotent (`AiConsentGateIntegrationTest`) |
| 7 403 gate, 0 AI calls | ✓ | all 5 AI routes 403 `AI_CONSENT_REQUIRED`, `verifyNoInteractions(aiProvider)`, 0 rows; fixtures grant consent |
| 8 consent screen | ✓ | `ai_consent_screen_test.dart` (blocked until agree, decline, retry, 403 fallback, privacy link, overflow); shots |
| 9 iOS 15.0 | ✓ | `release_config_test` (3 pbxproj configs, Podfile, AppFrameworkInfo) |
| 10 PrivacyInfo | ✓ | +UserID, ProductInteraction, audio not linked; plist test. Plugins (pub cache, locked): secure_storage 0.4.3, sqflite 2.4.6, url_launcher_ios 6.4.2 empty manifest; shared_prefs 2.6.2, permission_handler_apple 9.7.0 UserDefaults 1C8F.1; flutter_tts 4.2.5, speech_to_text 7.5.0, path_provider 2.6.0 (FFI) none, no required-reason API in sources; app: UserDefaults CA92.1, FileTimestamp C617.1 |
| 11 Info.plist | ✓ | 2 usage strings only, `ITSAppUsesNonExemptEncryption=false`, no ATS; flutter_tts podspec iOS 8.0 / Swift 4.2 (docs/release.md) |
| 12 merged release manifest | ✓ | `flutter build apk --release`: allowBackup false, usesCleartextTraffic false, targetSdk 36 (Play: API 36 from 2026-08-31, support.google.com/googleplay/android-developer/answer/11926913, knowledge verified 2026-12-05); debug-only NSC for 10.0.2.2/localhost |
| 13 signing | ✓ | key.properties config, debug fallback + warning, CI bundle refuses; `git check-ignore` ok; R8 default on, release APK built |
| 14 plugin re-check | ✓ | `flutter pub outdated`: permission_handler 13.1.1 (android 14.2.1), speech_to_text 7.5.0 latest (changelog: Flutter 3.44, built-in Kotlin); no bump |
| 15 manifest script | ✓ | real merged manifest OK; negative control: `ERROR: permission not in the allowlist: android.permission.READ_CONTACTS` exit 1; 10 unit controls; CI step |
| 16 policy = pages | ✓ | `/privacy` + `/account-deletion` fetched over HTTP, 13 shared phrases in both and the md; contact from `VOXA_SUPPORT_EMAIL` |
| 17 store-listing.md | ✓ | Data safety + App Privacy rows tagged with code, rating, UGC stance, review notes, store text |
| 18 009 carry-forward | ✓ | table below |
| 19 gates | ✓ | below; log grep 0 app hits; reviewer-ui pending |

### 009 carry-forward
CLOSED: ITSAppUsesNonExemptEncryption; consent names Gemini; manifest check covers ATS + cleartext; `<queries>` RecognitionService present; Data safety audio + Gemini; report + hide/filter; PrivacyInfo audio not linked; secrets script (missing dir exit 1, grep>=2 fails, anchored filter); ChatStreamWorkers cancel stops re-dispatch (test); throttle pins (recount once, strict clean source); 250 KB is the spec 009 AC11 rule (README/CI agree, files 35-98 KB); RETENTION_* constants + cron test; login Sign up wrap; gallery canvas (light paper present; tile 2 art is itself dark, canned-2.png opaque); Not-sent bodyMedium; 429 re-arm (`didUpdateWidget`); limit banner liveRegion (verified); home memo instance state; prod profile (Swagger off, docs/release.md HTTPS + compose notes); README owner list.
DEFERRED: ix_usage_counters_day (only past ~1M rows), rememberSuccess tx / login statement folding / deleteExpired index (LOW, small tables), CI duration (needs a CI run), store knowledge-file rules (via /improve), keyset paging, token purge, sign-up abuse controls. OWNER-ONLY: SystemBootTime/DiskSpace via Xcode report; accepted throttle residual risk.

### Tests (real counts; 009 baseline backend 433, mobile 708)
Backend `./mvnw -B verify` (JDK 21 docker, repo mounted): `Tests run: 448, Failures: 0, Errors: 0, Skipped: 0` `BUILD SUCCESS` (5:28), openapi.yaml in sync.
Mobile: `dart format --set-exit-if-changed` 0 changed; `flutter analyze --fatal-infos` No issues; `flutter test` `+759: All tests passed!`. CI scripts: secrets OK, README images OK (6 JPEGs).
Log grep on the full backend run: SENTINEL-NOTE 1, SENTINEL-REPLY 1, eyJ/Bearer 2: all deliberate `leak …` positive-control lines from tests on `main`; 0 from app threads; AIza 0.
Real Gemini smoke (owner .env, own project, down -v): consent 403→200 works; /chat 502 and /chat/stream `error`: owner GEMINI_CHAT_MODEL is a TODO placeholder, one retry with the example model timed out at 30 s; logs AIza/key=/prompt 0 (evidence/real-gemini-smoke.txt). Owner must set a valid chat model.

### Review shots (evidence/, folded 1080 px)
`v1-consent-light.jpg`, `v1-consent-dark-text200.jpg`, `v2-report-sheet-dark-text200.jpg`, `v2-hidden-reply-dark.jpg`, `v2-gallery-hidden-light-text200.jpg`, `v2-login-light-text200.jpg`

### Deviations
- Consent and policy say speech goes to the phone's speech service (Google/Apple), not "on device" (AC8/16 wording), since the default Android recognizer may stream audio.
- `no_ai_provider_test` regex narrowed to `gemini[-_]` so the brand name may appear in UI copy; key/model controls still fail.
- The gate runs before validation/ownership: without consent an invalid body or unknown conversation also gets 403 (tested).
- Gemini declared "shared" in Data safety (conservative); report review commitment set at 7 days (owner confirms).

### Owner-only checklist
- [ ] Upload keystore + key.properties, Play App Signing  - [ ] Play Console forms (Data safety, rating, audience, AI content, URLs)
- [ ] App Store Connect (App Privacy, age rating, review notes, demo account); Mac: pod install, signing, Xcode privacy report
- [ ] HTTPS hosting, `SPRING_PROFILES_ACTIVE=prod`, public `/privacy` and `/account-deletion`; backup retention figure in the 3 texts
- [ ] Production VOXA_SUPPORT_EMAIL, JWT_SECRET, a PAID-tier Gemini key and a valid GEMINI_CHAT_MODEL  - [ ] Physical-device speech + TTS check (Android, iOS)
- [ ] DESIGN_SYSTEM.md approvals (below, plus 009's four); commit to reviewing OPEN reports within 7 days

### DESIGN_SYSTEM.md proposals (not edited)
1 Bottom sheet: surfaceContainerHigh, 32% scrim, drag handle, xl top radius, max width formMaxWidth, bottom inset padding. 2 "Reported" hidden state: visibility_off + onSurfaceVariant text + tertiary "Show" (chat row and gallery tile). 3 Report affordance: 48dp outlined_flag in onSurfaceVariant beside AI content. 4 Consent pattern: scrolling list with actions pinned below.

## Round 2 (store-compliance CHANGES + LOWs) - commits c461265, 66dca4e, 30cadbb
1 Privacy policy in app: Profile row (after Log out) and a Create account link, both via shared `presentation/legal/privacy_link.dart` (same opener/toast as consent). Tests: `test/presentation/privacy_link_test.dart` (opens URL, 48dp, failure toast, 320/1280 x1/x2).
2 Dev URL guard: `core/config/release_config.dart` + `main.dart` show "This build is misconfigured" in release mode when API_BASE_URL or PRIVACY_POLICY_URL is not https; `tool/check_manifest.dart --api-base-url=… --privacy-policy-url=…` fails on http/emulator/missing/hostless (negative controls in `test/release/check_manifest_test.dart`, `test/core/config/release_config_test.dart`; CLI checked: http -> exit 1, https -> exit 0). docs/release.md step 3.
3 Free-tier disclosure ("On the free Gemini API tier, Google may use this content to improve its products and human reviewers may read it"): /privacy, /account-deletion, docs/privacy-policy.md, docs/store-listing.md, consent screen; shared-phrase test extended; paid tier in release.md, README and owner checklist.
4 release.md: bind 8080 to 127.0.0.1 (or unpublished) behind the TLS proxy; AUTH_TRUSTED_PROXY_HEADER only when the proxy is the only way in.
5 Report note counted in code points (`CodePointLimitFormatter`, counter = runes); 400 -> "note too long or has characters that can't be sent"; chat_view_model comments fixed; SET NULL reports dismissed (release.md query + store-listing). Deviation: V10 not edited (Flyway checksum would fail on upgraded DBs); the idempotency note sits in ReportService Javadoc instead.
6 Flag 24dp (contrast test: >= 3:1 on the dark ground); consent back arrow = "Not now" (PopScope; test); hidden tile says "Tap to view".
Self-check fix: Create account "Log in" left a lone "in" at 200% -> split like Login (30cadbb).

Results: backend `./mvnw -B verify` (repo root mounted): Tests run: 448, Failures: 0, Errors: 0, Skipped: 0, BUILD SUCCESS (5:22). Mobile: format 0 changed, analyze no issues, `flutter test` +776 all passed; secrets + README-image scripts OK. Log grep: SENTINEL/eyJ/Bearer hits are only the deliberate test positive controls on `main`; AIza 0.
Capture: 21 JPEGs in evidence/r2 (folded Pixel 10 Pro Fold, fresh dev-fake-ai stack, then down -v, font/night reset, emu kill); notes in [evidence/README.md](evidence/README.md).

### Round 2 review shots (evidence/r2/)
- v2-profile-dark-text200.jpg: Privacy policy row at 200%, dark
- v2-register-light-text200.jpg: Create account privacy link + fixed Log in wrap
- v2-consent-light.jpg: free-tier sentence in context
- v2-consent-back-toast-light.jpg: back arrow -> Home + "Not now" toast
- v2-chat-flag-dark.jpg: 24dp flags on the dark ground
- v2-gallery-hidden-dark-text200.jpg: hidden tile "Tap to view" at 200%

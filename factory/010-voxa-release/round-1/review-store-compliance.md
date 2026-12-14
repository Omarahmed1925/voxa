VERDICT: CHANGES

Release review (store compliance), job 010 round 1, branch factory/010-voxa-release @ efa4199. No release-* tag yet, so the whole repo is in scope.

### Findings

**HIGH (blocking): privacy policy can't be reached in the app after the first chat**
- `mobile/lib/presentation/screens/ai_consent_screen.dart:57,96-100` is the only in-app link to `AppConfig.privacyPolicyUrl`. That screen shows once, before consent. Profile (`mobile/lib/presentation/screens/profile_screen.dart:158-184`, Log out / Delete account) and register (`register_screen.dart`) have no link.
- Rule: Play User Data policy says the privacy policy must be in the Console field *and within the app*. Apple 5.1.1(i) says it must be "easily accessible" in the app.
- Fix: add a "Privacy policy" row in Profile, plus a link on Create account, using the same url_launcher path and error toast. Add a widget test. A matching "Delete account" help link to `/account-deletion` is optional.

**MEDIUM: a release build without dart-defines ships an HTTP emulator URL**
- `mobile/lib/core/config/app_config.dart:11-14` defaults `API_BASE_URL` to `http://10.0.2.2:8080`, and `privacyPolicyUrl` (:19-22) derives from it. Release cleartext is off, so a build without `--dart-define` (docs/release.md:39-40, :54) can't connect at all, and the privacy link is broken. That gets rejected under Apple 2.1 and Play's broken-functionality rule.
- Fix: fail fast in release (`kReleaseMode && !apiBaseUrl.startsWith('https://')` gives an assert/startup error), or add a CI/`check_manifest` step that rejects a non-HTTPS define. Add a test.

**MEDIUM (owner decision, non-blocking): what Gemini does with data depends on the API tier**
- `docs/privacy-policy.md` "Google Gemini" and `PrivacyPolicyPageController.java:54-57` say "under the Gemini API terms". On the unpaid tier, Google may use the content to improve its products and human reviewers may read it. Users should be told that, under Play User Data "comprehensive disclosure" and Apple 5.1.2(i).
- Fix: add an owner-only item to build.md and docs/release.md: use a paid (billing-enabled) tier, or add one sentence to the policy, both pages and the consent screen. `docs/store-listing.md:25-28` already ties the Data safety "shared" answer to this choice.

**LOW: Play target audience 13+ vs. Apple 13+**
- These are consistent. Note for the owner that Play's "Teen" from IARC and the target-audience answer must match the policy's "not for children under 13" (privacy-policy.md "Children").

### Verified OK (no action)
- Play AI-generated content: in-app Report on replies and images, with hide/filter and a context filter (`presentation/report/`, `content_reports` V10, 7-day review in docs/release.md:67-80). Apple 1.2: report + filter + contact in place. No user-to-user UGC.
- Apple 5.1.2(i): the consent screen names Google Gemini, lists what is sent and what is not sent, and links the policy. The server gates with 403 `AI_CONSENT_REQUIRED`.
- 5.1.1(v) / Play deletion: in-app Delete account (`profile_screen.dart:183`, `delete_account_dialog.dart`). The web `/account-deletion` page uses `VOXA_SUPPORT_EMAIL`, and prod refuses to start without it.
- Data safety and App Privacy rows match the code and `PrivacyInfo.xcprivacy` (email, name, user ID, other content, product interaction, audio not linked). Gemini is declared shared, and the platform recognizer is disclosed in the policy, consent screen and `NSSpeechRecognitionUsageDescription`.
- Privacy manifest: CA92.1 UserDefaults and C617.1 FileTimestamp. The plugin audit table is in build.md. SystemBootTime/DiskSpace (Flutter engine) is correctly listed as owner-only (Xcode report).
- `ITSAppUsesNonExemptEncryption=false` (HTTPS only), no ATS exceptions. iOS 15.0 in all 3 pbxproj configs and in the Podfile.
- Android: targetSdk 36 (meets the 2026-08-31 Play requirement), minSdk 24, compileSdk 37. Permissions are exactly INTERNET + RECORD_AUDIO + the AndroidX signature permission (allowlist justified). Release has allowBackup false and cleartext false; only debug has a network security config. `<queries>` covers RecognitionService/TTS. Signing comes from key.properties, and the CI bundle refuses debug signing.
- Content rating answers, UGC stance, review notes and the demo-account procedure (console fields only, nothing in git) are complete. Owner-only items (keys, console forms, HTTPS hosting, backup figure, Mac/physical-device checks, a valid GEMINI_CHAT_MODEL) are correctly listed in build.md.

### Applied Rules
- [all] Privacy policy in the Console and within the app (knowledge/store-google-play.md:49, verified 2026-12-05; store-app-store.md:31)
- [all] Data safety / App Privacy match the code (store-google-play.md:56; store-app-store.md:38, 45)
- [ios] Account deletion in-app (store-app-store.md:52); [android] target API (store-google-play.md:13)
- [all] UGC reporting/moderation (store-google-play.md:104; store-app-store.md:136)

### Flags for Improvement Cycle
- No rule is older than 30 days (all verified 2026-12-05, 9 days ago). Next re-verify is due 2027-01-04.
- Content is stale despite the date: store-google-play.md:10 still says "Target API 34 or higher"; the current requirement is 36.
- Rules are missing: Play AI-generated content policy (in-app report/flag), Apple 5.1.2(i) third-party AI disclosure, export compliance, Android backup exclusion, iOS minimum target, in-app privacy policy link, and the Gemini API tier's effect on data use. Add them via /improve.

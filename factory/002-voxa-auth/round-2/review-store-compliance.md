VERDICT: PASS

# Store compliance review: 002-voxa-auth, round 2 (final)

Reviewer: store-compliance. Branch `factory/002-voxa-auth`, HEAD `fa59517`. Round-2 range `b188ade..HEAD` (8 commits: `11c1659`, `1027444`, `2121e88`, `98bd5ab`, `01474f4`, `8697fe9`, `754945b`, `fa59517`).
Method: read-only. I read my round-1 review, the build.md "## Round 2" section (build.md:517 onward), the round-2 diff, README "Pending before release", factory/backlog.md, and the Android/iOS project files at HEAD. I did not rebuild anything.

## Findings

### Round-1 item O3: README pending list (X4, commit `8697fe9`)

| Required entry | README.md (HEAD) | Result |
|---|---|---|
| In-app account deletion (App Store + Play) | README.md:148 | present (unchanged) |
| Privacy policy, Play Data safety, App Store App Privacy | README.md:149 | present (unchanged) |
| **App Review demo account** | README.md:152 (new) | **added** |
| **Release signing with an upload key (Play App Signing)** | README.md:153 (new). It correctly says release builds still use the debug key; that matches `mobile/android/app/build.gradle.kts:32` `signingConfig = signingConfigs.getByName("debug")` | **added** |
| HTTPS for release builds | README.md:154 | present (unchanged) |
| App-level iOS privacy manifest (`ios/Runner/PrivacyInfo.xcprivacy`) | **not in README** (no file at `mobile/ios/Runner/PrivacyInfo.xcprivacy`, no README/build.md mention) | see O4. Round-1 O3 did not ask for this; it was recorded only in my round-1 "Pending" table. |

O3 is resolved as scoped in round 1: both of its requested entries are in README. build.md also maps it (build.md Round 2 table, row X4: "README.md:152-153").

### Round-2 changes: no store-relevant regression

| # | Check | Evidence | Result |
|---|---|---|---|
| 1 | No Android/iOS project change | `git diff b188ade..HEAD -- mobile/android mobile/ios` is **empty**. `git diff --stat b188ade..HEAD -- mobile/pubspec.yaml mobile/pubspec.lock` is also empty, so there are no new plugins or SDKs. | PASS |
| 2 | App id / SDK levels unchanged | `build.gradle.kts:8` namespace and `:19` applicationId `com.omar.voxa`; `:10` compileSdk 36; `:21` minSdk 24; `:23` targetSdk 36 | PASS |
| 3 | No new permissions | `mobile/android/app/src/main/AndroidManifest.xml:4` INTERNET only; the debug and profile manifests have INTERNET only (`src/debug/AndroidManifest.xml:6`, `src/profile/AndroidManifest.xml:6`); `mobile/ios/Runner/Info.plist` has 0 `*UsageDescription` / `NSAppTransportSecurity` keys | PASS |
| 4 | Cleartext only in debug builds | still only `src/debug/AndroidManifest.xml:10` | PASS |
| 5 | No credential logging added (mobile) | No added lines in the `mobile/lib` or `mobile/test` round-2 diff match `print(`, `debugPrint`, `log(`, `developer.`, `Logger`, `LogInterceptor` or `ProviderObserver`. The changes are UI-only: `app_text_field.dart`, `auth_header.dart`, theme, validators text, `error_interceptor.dart:8-9` message text, home/login/register/splash screens. Device logcat had 0 hits for password/`eyJ`/`Bearer `/token keys (build.md Round 2, "APK" paragraph). | PASS |
| 6 | No credential logging added (backend) | The round-2 diff of `backend/src/main` adds no log statements. `application.yml:19-23` (`logServerErrorDetail: false`) **reduces** logging: emails, rows and password hashes no longer reach the log on constraint violations. `DuplicateEmailIntegrationTest.java:36,59` proves this with a negative check (build.md "D1 details"). `JwtService.java` (HS256-only) logs nothing. | PASS (improved) |
| 7 | Sign-in options | Still email/password only; no new dependency. Sign in with Apple (store-app-store.md:111-116) still does not apply. | PASS (N/A) |
| 8 | User-facing text not misleading | The new network text "Can't connect. Check your internet connection and try again." (`error_interceptor.dart:8-9`) and the splash title "Couldn't connect to Voxa" (`splash_screen.dart:16`) replace developer-facing "backend" wording. That is better for App Review (Apple 2.1 completeness/placeholder text). App name stays Voxa (`AndroidManifest.xml:7`, `AppConfig.appName`). | PASS |

### Deferred / recorded for /improve (confirmed)

| Item | Where recorded | Status |
|---|---|---|
| **O1** iOS deployment target 13.0 → 15.0 (`project.pbxproj:349,475,526` still 13.0) | build.md:633 "Store O1: commit the iOS deployment target 15.0 ... needs a macOS host" | DEFERRED. Not blocking: `flutter build ios` migrates it before Xcode runs (round-1 O1). |
| Knowledge-base flags 1-11 from round 1 | factory/backlog.md:9 (target SDK item) and factory/backlog.md:10 (all other round-1 flags: Play/Apple account deletion, 4.8 wording, unsourced Play sign-in rule, sign-in-only-when-core, min API 21 → 24, iOS deployment target + Xcode/SDK minimum, upload-key signing, privacy manifest / policy / Data safety / App Privacy) | QUEUED for `/improve` |
| O2 regenerate and inspect the release merged manifest | not recorded in build.md "Deferred" | still open, LOW. Re-raised below as part of release prep; not blocking, because round 2 did not touch any manifest or dependency. |

### Pending before release (unchanged; not CHANGES)

| Item | Recorded | Status |
|---|---|---|
| **In-app account deletion (App Store + Play), plus Play web deletion link** | README.md:148; build.md "Pending / Deferred" | PENDING (proposed stage 8). Still a **hard release blocker** for both stores. |
| Privacy policy, Play Data safety, App Store App Privacy | README.md:149 | PENDING |
| App Review demo account | README.md:152 | PENDING |
| Release signing with an upload key | README.md:153 | PENDING |
| HTTPS for release builds | README.md:154 | PENDING |
| App-level iOS privacy manifest | backlog.md:10 (knowledge rule only); not in README | PENDING (see O4) |
| Android auto-backup exclusion for flutter_secure_storage (security INFO-4) | build.md:634 | PENDING. This is also relevant to the Data safety answers about data stored on the device and in backups. |

### Non-blocking observations

**O4 (LOW): add the iOS privacy manifest to README "Pending before release".** The caller's brief expects it there, but README.md:146-154 does not list it, and neither does build.md. The only SDK added so far (`flutter_secure_storage_darwin`) ships its own manifest, so there is no gap today. Future stages (STT/TTS, Gemini, image generation, any analytics) may use required-reason APIs or listed SDKs. Add one line in a later docs pass, for example: "App-level `ios/Runner/PrivacyInfo.xcprivacy` (required-reason APIs, tracking = false, collected data types matching App Privacy)".

**O2 (LOW, carried over): inspect a freshly built release merged manifest** (`flutter build appbundle --release`) before the first store upload. Expect only `INTERNET` plus the AndroidX signature-level `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`.

## Applied Rules
- [all] No credentials in logs: spec.md §9 / AC6b, request.md AC6 (from knowledge/security.md)
- [android] Request only necessary permissions (knowledge/store-google-play.md:29-34)
- [ios] Request permissions only when needed (knowledge/store-app-store.md:61-66)
- [android] Target API level (knowledge/store-google-play.md:11-16). **Stale (says 34)**; overridden by the official Play target-SDK page (API 36, verified in job 001). Queued at backlog.md:9.
- [android] Minimum API level (knowledge/store-google-play.md:18-23). Actual floor: Flutter 3.50.2 default 24.
- [android]/[ios] In-app account deletion (knowledge/store-google-play.md:61-66, knowledge/store-app-store.md:50-55): pending
- [ios] Sign in with Apple when third-party login is offered (knowledge/store-app-store.md:111-116): N/A
- [ios] Privacy manifest (knowledge/store-app-store.md:43-48): pending (O4)
- [all] Privacy policy / Data safety / App Privacy (knowledge/store-google-play.md:47-59, knowledge/store-app-store.md:29-41): pending
- [all] Cleartext only in debug, HTTPS in production (spec.md §9, knowledge/security.md)

## Flags for Improvement Cycle (/improve)
No new flags this round. All 11 round-1 flags are queued at factory/backlog.md:9-10. The core point still stands: both store knowledge files carry a "Last verified: 2026-12-05" date (store-google-play.md:5 and per entry) that does not reflect a real check against official sources, so every rule cited above counts as unverified until `/improve` re-fetches it. The first rules to re-check are target API (stale) and account deletion (needed for stage 8).

## Recommendation
PASS. O3 is closed: README.md:152-153 now lists the App Review demo account and release signing with an upload key, next to account deletion (:148), privacy policy / Data safety / App Privacy (:149) and HTTPS (:154). Round 2 did not touch `mobile/android`, `mobile/ios` or the pubspec, so the app id, SDK levels (min 24, target/compile 36), permissions (INTERNET only) and debug-only cleartext are unchanged. No credential logging was added. The backend change (`application.yml:19-23`) removes emails and password hashes from constraint-violation logs. O1 is deferred at build.md:633, and the knowledge flags are queued at backlog.md:9-10. The release-blocking pending items (account deletion first) stay pending, not CHANGES. In a later docs pass, add the iOS privacy manifest to README's pending list (O4).

VERDICT: PASS

# Store compliance review: 002-voxa-auth, round 1

Reviewer: store-compliance. Branch `factory/002-voxa-auth` (HEAD `076d911`). Scope: request.md AC6 and spec.md §9 (spec.md:438-456).
Method: read-only. I read the spec, build.md, README, the Android/iOS project files and the merged manifests, and I grepped the mobile and backend sources for logging. I also checked the Flutter 3.50.2 SDK sources at `C:/flutter` and the pub-cache sources for `dio` 5.11.1 and `flutter_secure_storage` 11.2.0. I did not rebuild anything.

## Findings

### Checked now (spec.md §9 "CHANGES only for these")

| # | Check | Evidence | Result |
|---|---|---|---|
| 1 | No password or token in mobile logs | `mobile/lib` has no `print(`, `debugPrint(`, `log(`, `developer.log`, `debugLogDiagnostics` or `ProviderObserver`. The only logger is `LogInterceptor`, and only in `kDebugMode` (`mobile/lib/data/api/dio_factory.dart:62`), with `requestHeader/responseHeader/requestBody/responseBody = false` (`:63-66`). The main Dio (`:42`) and the refresh Dio (`:54`) both use it. With those flags, dio 5.11.1 `LogInterceptor` prints only the URI, method, timeouts and `extra`. `extra` holds only the booleans `requiresAuth`/`retried` (`auth_interceptor.dart:23-24`). On error it prints `DioException.toString()`, which wraps `ServerException.toString()` (`app_exception.dart:28-29`: status, code, user-facing message only). Request DTOs and models override `toString` to mask secrets (`login_request_dto.dart:10`, `register_request_dto.dart:19`, `refresh_token_request_dto.dart:10`, `auth_response_dto.dart:24`, `auth_session.dart:17`, `login_request.dart:8`, `register_request.dart:13`). Test: `mobile/test/data/api/dio_logging_test.dart`. Device logcat evidence: build.md:395-397. | PASS |
| 2 | No password, token or `JWT_SECRET` in backend logs | There are only five log statements in `backend/src/main/java`: `AuthService.java:121` (`"Login failed"`, DEBUG, no identifiers); `RefreshTokenService.java:94` (user id and count only); `JwtSecretPolicy.java:40` (fixed dev warning); `GlobalExceptionHandler.java:68,77` (5xx only, stack traces). 4xx paths log only the exception class name (`GlobalExceptionHandler.java:79-80`), so rejected values such as passwords never reach the log. Auth DTOs, `JwtProperties`, `User` and `RefreshToken` mask secrets in `toString` (`JwtProperties.java:28-29`, `auth/dto/*.java`). The secret checks sit at class level so that Boot's failure report cannot print the value (`JwtProperties.java:12-13`). `application.yml` sets no logging levels and no `show-sql`. Grep evidence (compose logs, Maven, CI, flutter test, all 0 hits): build.md:380-393. | PASS |
| 3 | Tokens only in Keychain/Keystore-backed storage | `flutter_secure_storage` ^11.2.0 (`mobile/pubspec.yaml`). No `shared_preferences` (build.md:392). | PASS |
| 4 | No new permissions | `git diff main...HEAD -- mobile/android mobile/ios` is empty. Main manifest declares only `INTERNET` (`mobile/android/app/src/main/AndroidManifest.xml:4`). The plugin's own manifest is empty (`flutter_secure_storage-11.2.0/android/src/main/AndroidManifest.xml`). The debug merged manifest, built after the plugin was added (2026-12-06 16:50, after commit `7f2cbe4` at 16:48; `build/flutter_secure_storage` exists and `GeneratedPluginRegistrant.java:19` registers the plugin), has `INTERNET` (`:15`) plus the app-private, signature-level `com.omar.voxa.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION` (`:35`). AndroidX generates that permission and users never see it. iOS `Info.plist` has no `NS*UsageDescription` keys. | PASS |
| 5 | Cleartext only in debug builds | `usesCleartextTraffic="true"` appears only in `mobile/android/app/src/debug/AndroidManifest.xml:10`. The profile manifest has only `INTERNET`. The release merged manifest has no `usesCleartextTraffic`. iOS `Info.plist` has no `NSAppTransportSecurity` exception. | PASS |
| 6 | Sign-in options | Email/password only. The dependencies are only `dio`, `flutter_riverpod`, `go_router`, `material_ui` and `flutter_secure_storage`: no `google_sign_in`, `sign_in_with_apple`, Facebook, Firebase or analytics SDK. The screens have no social buttons. So the store-app-store.md:111-116 rule ("Sign in with Apple if other sign-ins offered") **does not apply yet**. **Future check:** if any third-party or social login is ever added, re-verify App Store guideline 4.8 (Login Services) against the official page and add Sign in with Apple (or a 4.8-compliant equivalent) in the same job. | PASS (N/A) |
| 7 | Sign-in required only when core | Every feature (history, AI quota) is per-user (spec.md §9). That justifies requiring sign-in under store-app-store.md:118-123 and store-google-play.md:122-127 (Apple 5.1.1(v): registration is allowed when the app has significant account-based features; this needs re-verification, see the flags below). | PASS |

### Stage-1 baseline after the Flutter 3.50.2 / AGP 9.3.1 upgrade

| Item | Expected | Evidence | Result |
|---|---|---|---|
| Android applicationId / namespace | `com.omar.voxa` | `mobile/android/app/build.gradle.kts:8,19`; merged manifests `package="com.omar.voxa"` | holds |
| iOS bundle id | `com.omar.voxa` | `mobile/ios/Runner.xcodeproj/project.pbxproj:371,550,572` (tests: `com.omar.voxa.RunnerTests`) | holds |
| App name | Voxa | `AndroidManifest.xml:7` `android:label="Voxa"`; `Info.plist:7-8` `CFBundleDisplayName`, `:15-16` `CFBundleName` | holds |
| minSdk | 24 | `build.gradle.kts:21`; merged manifests `minSdkVersion="24"`; equals Flutter 3.50.2's default (`C:/flutter/.../FlutterExtension.kt:26`) and the plugin's floor (`flutter_secure_storage-11.2.0/android/build.gradle:30`) | holds |
| targetSdk / compileSdk | 36 / 36 | `build.gradle.kts:23` / `:10`; merged manifests `targetSdkVersion="36"`; equals Flutter 3.50.2's defaults (`FlutterExtension.kt:23,34`). Meets the Play requirement (API 36 for new apps/updates from 2026-08-31; verified on the official page in job 001's review) | holds |
| AGP / Gradle | 9.3.1 / 9.5.0 | `mobile/android/settings.gradle.kts:22`; `gradle-wrapper.properties`. A debug APK was built with it (`build/app/outputs/flutter-apk/app-debug.apk`, 2026-12-06 16:52) | OK |
| Main-manifest permissions | only INTERNET | see check 4 | holds |
| Cleartext | debug only | see check 5 | holds |
| iOS deployment target | Flutter minimum | `project.pbxproj:349,475,526` = **13.0**; `ios/Flutter/AppFrameworkInfo.plist` `MinimumOSVersion` = 13.0 | see observation O1 |

**Merged release manifest caveat:** `build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml` is dated 2026-12-05 22:51. That is before the upgrade commit (`50c7e73`, 2026-12-06 00:05) and before `flutter_secure_storage` was added, so it is stale. I used it only for the release-vs-debug comparison: apart from the debug overlay (cleartext, debuggable) it matches the fresh debug merged manifest. The plugin contributes an empty manifest, so I expect no difference. Still, the next release build should be inspected (O2).

### Non-blocking observations

**O1 (MEDIUM, non-blocking): the iOS deployment target in source is below the Flutter 3.50.2 minimum.**
- Current: `IPHONEOS_DEPLOYMENT_TARGET = 13.0` (`project.pbxproj:349,475,526`) and `MinimumOSVersion` 13.0 in `AppFrameworkInfo.plist`. The Flutter 3.50.2 template uses 15.0 (`C:/flutter/packages/flutter_tools/templates/app/ios.tmpl/Runner.xcodeproj/project.pbxproj.tmpl:383`).
- Why it doesn't block: `flutter build ios` runs `IOSDeploymentTargetMigration` (`flutter_tools/lib/src/ios/mac.dart:137`, `ios_deployment_target_migration.dart:85-120`). It rewrites 13.0 to 15.0 and removes `MinimumOSVersion` from `AppFrameworkInfo.plist` before Xcode runs, so a shipped binary cannot carry the stale value. The upgrade commit `50c7e73` is on `main` and outside this job's diff. iOS builds are impossible on this Windows host (build.md "Pending").
- Suggestion: commit the migrated values (15.0 x3, and drop `MinimumOSVersion`) in a later stage, or let the first macOS build do it and commit the result. Then the reviewable baseline matches the shipped one. This is what job 001's review predicted ("newer Flutter versions may raise it above 13.0").

**O2 (LOW): regenerate and inspect the release merged manifest before release.** Run `flutter build appbundle --release` (or `:app:processReleaseMainManifest`) and confirm that only `INTERNET` and the AndroidX signature permission are present.

**O3 (LOW): build.md and README "Pending" lists differ slightly.** Both record account deletion (build.md:507, README.md:148). README does not list the App Review demo account (build.md:509), and neither lists release signing. Release signing is still the template TODO: release builds are signed with the debug key (`build.gradle.kts:28-33`). Add both to README's "Pending before release" in a later docs pass.

### Pending (later stage; not CHANGES)

| Item | Recorded | Status |
|---|---|---|
| **In-app account deletion required before release (App Store + Play)** | build.md:507 ("Proposed for stage 8 ... `DELETE /api/v1/me` ... Play also expects a web deletion-request link"); README.md:148 | PENDING (stage 8). Confirmed recorded in both places. Accounts exist from this stage on, so this is a **release blocker** for both stores until it is done. |
| Privacy policy (email and display name now collected) | build.md:508; README.md:149 | PENDING (before release) |
| Play Data safety form (email, name, account identifiers, auth tokens kept on the device) | build.md:508; README.md:149 | PENDING (before release) |
| App Store App Privacy details | build.md:508; README.md:149 | PENDING (before release) |
| App-level iOS privacy manifest (`ios/Runner/PrivacyInfo.xcprivacy`) | not in either list | PENDING (before release). The only new SDK, `flutter_secure_storage_darwin` 0.4.3, ships its own `PrivacyInfo.xcprivacy` (no tracking, no required-reason APIs, no collected data types), so this job adds no SDK declaration gap. |
| App Review demo account | build.md:509 | PENDING (before submission) |
| Release signing (upload key / Play App Signing) | not in this job's lists (job 001 review) | PENDING (before release) |
| HTTPS for release builds | build.md:512; README.md:152 | PENDING (pre-deployment). Cleartext is already blocked in release. |

## Applied Rules
- [all] No credentials in logs: spec.md §9 and AC6b, request.md AC6 (from knowledge/security.md)
- [android] Request only necessary permissions (knowledge/store-google-play.md:29-34)
- [ios] Request permissions only when needed (knowledge/store-app-store.md:61-66)
- [android] Target API level (knowledge/store-google-play.md:11-16). **Stale (says 34).** Overridden by the official Play target-SDK page as verified in job 001's review (API 36 since 2026-08-31).
- [android] Minimum API level (knowledge/store-google-play.md:18-23, "21+"). The actual floor is Flutter 3.50.2's default of 24.
- [android] In-app account deletion (knowledge/store-google-play.md:61-66), recorded as pending
- [ios] In-app account deletion (knowledge/store-app-store.md:50-55), recorded as pending
- [ios] Sign in with Apple if third-party sign-in is offered (knowledge/store-app-store.md:111-116). N/A.
- [ios]/[android] Don't require sign-in unless core (knowledge/store-app-store.md:118-123, knowledge/store-google-play.md:122-127). Justified.
- [ios] Privacy manifest / third-party SDK declarations (knowledge/store-app-store.md:43-48), pending
- [all] Privacy policy, Data safety, App Privacy (knowledge/store-google-play.md:47-59, knowledge/store-app-store.md:29-41), pending
- [all] Cleartext only in debug, HTTPS in production (spec.md §9, knowledge/security.md)

## Flags for Improvement Cycle (/improve)
Both store files were written from memory. Their "Last verified: 2026-12-05" dates (store-google-play.md:5, store-app-store.md:5 and every entry) do not reflect real verification, so I treat every rule I relied on as unverified. In priority order for the next `/improve` cycle:
1. **store-google-play.md:11-16 (Target API): stale. It says 34; the current requirement is 36.** This is already in the backlog as "improve: google play target sdk rule". Change the source to https://developer.android.com/google/play/requirements/target-sdk.
2. **store-google-play.md:61-66 (Account deletion): wrong source.** It cites the Data safety page (answer/10787469). Re-verify against Play's dedicated account-deletion policy (the in-app path **and** a web link for deletion requests, plus the matching Data safety declaration). Record both requirements; stage 8 depends on this rule.
3. **store-app-store.md:50-55 (Account deletion):** re-verify against App Store Review Guideline 5.1.1(v), including whether it allows a temporary deactivation-only option and what it says about revoking Sign in with Apple tokens.
4. **store-app-store.md:111-116 (Sign in with Apple):** re-verify the guideline 4.8 wording. 4.8 was revised to accept an equivalent privacy-focused login service, so "must offer Sign in with Apple" may be inaccurate. Already noted as an unverified seed (spec.md §9, build.md:515).
5. **store-google-play.md:115-120 ("offer standard options (Google Sign-In, Facebook, biometric)"): probably not a real Play policy.** Find a source or delete the rule.
6. **store-app-store.md:118-123 and store-google-play.md:122-127 (Sign-in not required unless core):** re-verify against App Store guideline 5.1.1(v) and find a real Play source; the Play one may not exist as a policy.
7. **store-google-play.md:18-23 (Minimum API "21"):** replace with "the Flutter SDK's default `minSdkVersion`" (24 in 3.50.2, `FlutterExtension.kt:26`).
8. **store-app-store.md (missing rule):** add "iOS deployment target ≥ the Flutter SDK minimum (15.0 in Flutter 3.50.2; flutter_tools `ios_deployment_target_migration.dart`)" and the App Store Connect minimum Xcode/SDK for uploads (https://developer.apple.com/news/upcoming-requirements/). This carries over from job 001 and is now concrete because of O1.
9. **store-app-store.md:43-48 (Privacy manifest):** re-verify when an app-level manifest is required (required-reason APIs, listed third-party SDKs). The "iOS 17+" wording is imprecise.
10. **store-google-play.md:47-59 and store-app-store.md:29-41 (Privacy policy, Data safety, App Privacy):** re-verify against the official pages before the release stage, which will declare account data for the first time.
11. **store-google-play.md (missing rule):** release uploads must be signed with an upload key (Play App Signing), never the debug key. This carries over from job 001.

## Recommendation
PASS. No password, token or JWT secret is logged anywhere in the mobile or backend code. The stage-1 Android baseline (ids, app name Voxa, minSdk 24, target/compileSdk 36, only INTERNET, cleartext debug-only) holds after the Flutter 3.50.2 / AGP 9.3.1 upgrade. Sign-in is email/password only, so Sign in with Apple does not apply yet. In-app account deletion is correctly recorded as pending in build.md:507 and README.md:148, and it is a hard blocker for both stores before release. Commit the iOS 13.0 → 15.0 deployment-target migration in a later stage (O1), and fix knowledge/store-*.md in the next /improve cycle, starting with the target-API and account-deletion rules.

VERDICT: CHANGES

### Findings

**MEDIUM: iOS 15.0 is not "everywhere" (one file left at 13.0)**
- `mobile/ios/Flutter/AppFrameworkInfo.plist:24` still has `MinimumOSVersion` = `13.0`. The job moved the three `IPHONEOS_DEPLOYMENT_TARGET` entries (`project.pbxproj:353,479,530`) and the Podfile (`platform :ios, '15.0'`), but not this file. The App Frameworks bundle then declares a lower minimum than the app.
- Fix: set it to `15.0`. Also add this file to the check in `mobile/test/release/release_config_test.dart`, so the test enforces the "everywhere" claim in spec AC 19(b).
- Risk: a mismatch is not a rejection by itself, but it contradicts the stated target and can trigger a build or validation warning on the first Mac build.

**Checked and correct (no action)**
- Android backup: `AndroidManifest.xml` sets `allowBackup="false"` and also points `fullBackupContent` (API <= 30) and `dataExtractionRules` (API 31+) at rule files. Both rule files exclude `FlutterSecureStorage.xml` and `FlutterSecureKeyStorage.xml` from cloud-backup and device-transfer. I checked these names against flutter_secure_storage 11.2.0 (`DEFAULT_PREF_NAME` and `KEY_STORAGE_PREFIX`). The app uses the default `AndroidOptions()` (`secure_token_storage.dart:18`), so no custom prefs name changes them.
- Permissions are unchanged: only `INTERNET` and `RECORD_AUDIO`. minSdk 24 and targetSdk 36 are unchanged (`build.gradle.kts:23,25`).
- `PrivacyInfo.xcprivacy` is well formed. Tracking is false, tracking domains are empty, and email, name, other user content and audio are declared as linked, app functionality, not tracking. UserDefaults reason `CA92.1` fits shared_preferences. FileTimestamp reason `C617.1` fits the image cache in the app container. The file is referenced in `project.pbxproj` (file reference, Runner group, Resources build phase).
- Podfile: `permission_handler` is limited to `PERMISSION_MICROPHONE` and `PERMISSION_SPEECH_RECOGNIZER`, which matches the two usage strings in `Info.plist:25,27`. No other sensitive iOS permission is compiled in.
- README "Pending before release" is consistent with what shipped. It makes no false claim that store forms are done.

**LOW: privacy manifest accuracy, for the release job (not blocking)**
- `PrivacyInfo.xcprivacy:62-72`: audio is declared "linked" even though Voxa stores no audio. This is conservative and the file says so. Settle it together with the App Privacy form.
- The manifest does not list the SystemBootTime and DiskSpace categories. Plugin manifests may cover them, and the Xcode privacy report on a Mac is the only way to confirm. This is already planned in the README.

### Missing from the deferral list (add to release job scope)
1. iOS `ITSAppUsesNonExemptEncryption` in `Info.plist`: the export compliance answer, needed for every upload. It is not in the list.
2. Apple 5.1.1(v) / 5.1.2(i): in-app account deletion exists, but the consent screen must name Google Gemini as the third party that receives user content. This is already deferred; keep the wording requirement.
3. iOS App Transport Security: the dev HTTP backend URL must not ship. It is covered by "HTTPS" but should explicitly include `NSAppTransportSecurity` and Android `usesCleartextTraffic` / network security config in the release manifest check.
4. Android 11+ package visibility: check whether speech_to_text needs a `<queries>` entry for `RecognitionService` in the merged release manifest. It is not in the manifest now.
5. Play Data Safety must also declare the audio sent to the platform recognizer, and the Gemini data sharing. Both are in the "forms" item but not spelled out.
6. Apple 1.2 / Play UGC policy: the report action and a block or filter path are deferred. Release cannot go out without them, because AI replies are generated content.

### Applied Rules
- [ios] Privacy manifest declares used APIs (knowledge/store-app-store.md:43, verified 2026-12-05)
- [android] Target API requirement (knowledge/store-google-play.md:13, verified 2026-12-05)
- [all] Privacy policy and data forms (store-google-play.md:47, store-app-store.md:29, verified 2026-12-05)

### Flags for Improvement Cycle
- The store knowledge files were last verified 2026-12-05 (8 days ago), which is fresh. They have no rule on Android backup or data-extraction exclusion, on iOS minimum deployment target, or on export compliance. Add them.

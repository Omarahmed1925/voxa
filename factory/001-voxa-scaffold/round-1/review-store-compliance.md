VERDICT: PASS

# Store-Compliance Review: 001-voxa-scaffold, round 1

Reviewer: store-compliance. Branch: `factory/001-voxa-scaffold` (HEAD `c50666f`). Review date: 2026-12-05.
Scope: only the stage-1 baseline (request.md:36 AC7, spec.md:309-330 §9). Every other store topic is listed as **pending (later stage)**. None of them is a CHANGES item.

## Baseline checks (in scope)

| # | Item | Expected (spec §9) | Found | Status |
|---|---|---|---|---|
| 1 | Android `namespace` | `com.omar.voxa` | `mobile/android/app/build.gradle.kts:9` `namespace = "com.omar.voxa"` | PASS |
| 2 | Android `applicationId` | `com.omar.voxa` | `mobile/android/app/build.gradle.kts:24` `applicationId = "com.omar.voxa"`. `MainActivity.kt:1` is `package com.omar.voxa`. The merged manifests (debug + release) have `package="com.omar.voxa"`. | PASS |
| 3 | iOS bundle id, Runner target, all configs | `com.omar.voxa` | `mobile/ios/Runner.xcodeproj/project.pbxproj:371` (Profile), `:550` (Debug), `:572` (Release): `PRODUCT_BUNDLE_IDENTIFIER = com.omar.voxa;`. RunnerTests uses `com.omar.voxa.RunnerTests` (`:387`, `:404`, `:419`), which is the normal test-target suffix. `Info.plist:11-12` `CFBundleIdentifier = $(PRODUCT_BUNDLE_IDENTIFIER)`. | PASS. Android and iOS ids match. |
| 4 | Android app name | `Voxa` | `mobile/android/app/src/main/AndroidManifest.xml:7` `android:label="Voxa"`. Release merged manifest line 41 has `android:label="Voxa"`. | PASS |
| 5 | iOS app name | `Voxa` | `mobile/ios/Runner/Info.plist:7-8` `CFBundleDisplayName = Voxa`; `:15-16` `CFBundleName = Voxa` | PASS |
| 6 | Android `minSdk` | Explicit integer, at least the Flutter default | `build.gradle.kts:26` `minSdk = 24`. That equals the installed Flutter 3.35.4 default (`flutter_tools/.../FlutterExtension.kt:26` `minSdkVersion: Int = 24`). Merged manifests: `minSdkVersion="24"`. | PASS |
| 7 | Android `targetSdk` | Explicit integer that meets the current Play requirement | `build.gradle.kts:28` `targetSdk = 36`. Merged manifests (debug + release): `targetSdkVersion="36"`. **Verified independently** (see the note below). | PASS |
| 8 | Android `compileSdk` | ≥ targetSdk | `build.gradle.kts:11` `compileSdk = 36` (equals the Flutter 3.35.4 default `compileSdkVersion: Int = 36`) | PASS |
| 9 | iOS deployment target | Explicit and consistent; Podfile if one exists | `project.pbxproj:349` (Profile), `:475` (Debug), `:526` (Release): `IPHONEOS_DEPLOYMENT_TARGET = 13.0;`. No target-level override exists (only these 3 entries). `mobile/ios/Flutter/AppFrameworkInfo.plist:23-24` `MinimumOSVersion = 13.0`. There is **no Podfile** because no plugins use pods yet, so nothing can disagree. | PASS |
| 10 | Android permissions | Only `INTERNET` | `src/main/AndroidManifest.xml:4` has only `android.permission.INTERNET`, which is a normal permission with no runtime prompt. The release merged manifest also has `com.omar.voxa.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. AndroidX core adds it automatically, it is declared `protectionLevel="signature"`, and it is app-private (not user-facing, not a Play-sensitive permission). | PASS |
| 11 | iOS permissions | No usage-description keys | `Info.plist` has no `*UsageDescription` keys (grep over `mobile/ios/Runner`: none) | PASS |
| 12 | Cleartext | Debug manifest only; no global ATS exception | `src/debug/AndroidManifest.xml:10` `<application android:usesCleartextTraffic="true"/>`. `src/main/AndroidManifest.xml:6-9` does not set it. `src/profile/AndroidManifest.xml` (INTERNET only, `:6`) has no cleartext. The release merged manifest (`mobile/build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml:41`) has no `usesCleartextTraffic` and no `networkSecurityConfig`. iOS: no `NSAppTransportSecurity` / `NSAllowsArbitraryLoads` anywhere in `mobile/ios/Runner`. | PASS |

### targetSdk claim: independently verified
build.md:80 says Play requires API 36 from Aug 31 2026. I fetched https://developer.android.com/google/play/requirements/target-sdk on 2026-12-05 (the page says "Last updated 2026-12-03 UTC"). It reads:
> "Starting August 31 2026: New apps and app updates must target Android 16 (API level 36) or higher to be submitted to Google Play; except for Wear OS and Android Automotive OS apps, which must target Android 15 (API level 35) or higher, and Android TV and Android XR apps, which must target Android 14 (API level 34) or higher. Existing apps must target Android 15 (API level 35) or higher to remain available to new users..."

Voxa is a phone app, so `targetSdk = 36` meets the requirement that is in force today. The claim is **verified**.

Evidence for the merged manifests: I read the existing build outputs in `mobile/build/app/intermediates/merged_manifest/{debug,release}/...` (timestamp 2026-12-05 22:51). I did not rebuild them. They match the source files and the build.md:230 claim.

## Non-blocking observations
- **Release signing:** `build.gradle.kts:33-38` still signs release builds with the debug key (template TODO). Play rejects debug-signed uploads. Release signing is out of scope (spec.md:281), so this is **pending (before release)**.
- **Pinned SDK levels:** pinning `compileSdk`/`targetSdk`/`minSdk` explicitly (`build.gradle.kts:10`) makes the values reviewable, but a future Flutter upgrade will no longer bump them automatically. build.md:75 says stable 3.50.2 is available. If the SDK is upgraded, re-check these values against that Flutter's `FlutterExtension.kt` defaults and against the Play page. The iOS minimum must be re-checked too, because newer Flutter versions may raise it above 13.0.
- **App Store build-SDK requirement:** Apple sets a minimum Xcode / iOS SDK for uploads, which is separate from the deployment target. I did not verify it. It is not checkable on this Windows host, and iOS builds are out of scope (spec.md:280). It is **pending**, and knowledge/store-app-store.md does not cover it (see the flags below).

## Deferred items (pending, later stage; not CHANGES)
| Item | Status | Stage (spec.md:323-330) |
|---|---|---|
| Permission justification / rationale UI (microphone) | pending (later stage) | 5 |
| Camera / location / contacts / files only when needed | pending (later stage). None requested in stage 1. | 5+ |
| Privacy policy URL and coverage | pending (later stage) | before release |
| Google Play Data safety form | pending (later stage) | before release |
| iOS App Privacy details | pending (later stage) | before release |
| iOS privacy manifest (`PrivacyInfo.xcprivacy`) and third-party SDK declarations | pending (later stage). None exists yet (no `*.xcprivacy` under `mobile/ios`). | before release |
| In-app account deletion | pending (later stage) | 2+ |
| Sign-in policy (sign-in options, Sign in with Apple if third-party login is offered, sign-in only for the core function) | pending (later stage) | 2 |
| Payments / IAP / subscriptions / trials / pricing | N/A unless added. pending (later stage). | n/a |
| Content rating (IARC / age rating), UGC and AI-generated content moderation | pending (later stage) | 4 / 7 |
| Store metadata: name/description/keywords, screenshots, artwork | pending (later stage) | 9 |
| Prohibited behavior (ads, spoofing, malware, accessibility monetization) | pending (later stage). Stage 1 has no ads, SDKs, or analytics, so nothing applies yet. | ongoing |
| Release signing | pending (before release) | out of scope |

## Applied Rules
- [android] Target API level meets the current Play requirement. knowledge/store-google-play.md:11-16 says "34 or higher". **That is stale.** It is overridden by the official page fetched 2026-12-05: API 36 for new apps/updates from 2026-08-31.
- [android] Minimum API level documented (knowledge/store-google-play.md:18-23, "21+"). The actual floor is Flutter 3.35.4's default, which is 24.
- [android] Request only necessary permissions (knowledge/store-google-play.md:29-34)
- [ios] Request permissions only when needed (knowledge/store-app-store.md:61-66)
- [all] Cleartext debug-only and HTTPS in production (spec.md:299 and §9, from knowledge/security.md)
- [all] Deferred-item rules that are cited but not enforced this round: privacy policy, Data safety, App Privacy, privacy manifest, account deletion, sign-in, IAP, content rating, UGC, metadata (knowledge/store-google-play.md:47-170, knowledge/store-app-store.md:29-191)

## Flags for Improvement Cycle (/improve)
Both knowledge files were written from memory. Their "Last verified: 2026-12-05" dates (store-google-play.md:5, store-app-store.md:5 and every entry) **do not reflect real verification**. Treat every rule as unverified and re-check it against official sources:
1. **store-google-play.md:11-16 (Target API level): stale.** It says 34. The official page (https://developer.android.com/google/play/requirements/target-sdk, updated 2026-12-03) requires **API 36** for new apps/updates since 2026-08-31, and API 35 for existing apps to stay visible to new users. Wear OS/Automotive need 35; TV/XR need 34. Update the rule, and change its source URL to the developer.android.com page above. The cited support.google.com/answer/11926913 page was not checked.
2. **store-google-play.md:18-23 (Minimum API "21"):** this is a "recommendation" with no real source. Replace it with "the installed Flutter SDK's default `minSdkVersion`" (currently 24) and cite flutter_tools `FlutterExtension.kt` or the Flutter docs.
3. **store-google-play.md (missing rule):** add "Release uploads must be signed with an upload key (Play App Signing), never the debug key."
4. **store-app-store.md (missing rules):** add the minimum Xcode / iOS SDK required for App Store Connect uploads (https://developer.apple.com/news/upcoming-requirements/), and add "iOS deployment target ≥ the Flutter SDK's minimum".
5. **store-app-store.md:43-48 (Privacy manifest):** re-verify against Apple's privacy-manifest and required-reason-API docs. The current text ("iOS 17+") is imprecise about when the manifest is required (required-reason APIs and listed third-party SDKs).
6. **store-app-store.md:129-134 (Age rating "IARC"):** Apple runs its own age-rating questionnaire, not IARC. Re-verify the current rating tiers.
7. **All remaining entries in both files** (permissions, privacy policy, Data safety, account deletion, billing, sign-in, UGC, metadata, prohibited behavior) cite generic "Google Play Policy" / "App Store Review Guidelines" sources with fabricated verification dates. Re-verify each one against the specific official policy page and record the real date before stage 2, which introduces accounts and sign-in.

## Recommendation
The stage-1 store baseline passes: ids, app name, SDK levels (targetSdk 36 verified against the official Play page), the iOS deployment target, permissions, and cleartext scoping are all correct and consistent. Nothing has to change in this round. Correct the stale target-API rule in knowledge/store-google-play.md during the next /improve cycle.

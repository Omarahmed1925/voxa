VERDICT: PASS

Release review (store compliance), job 010 round 2, worktree .wt/010 @ 8bd391f. Diff 311032e..HEAD checked against the round-1 CHANGES.

### Round-1 items: all closed
- HIGH, in-app privacy policy: fixed. `presentation/legal/privacy_link.dart` is the shared opener and failure toast. It is used by the Profile row (`profile_screen.dart:166-177`, after Log out and before Danger zone), Create account (`register_screen.dart:150-157`, reachable before sign-up) and consent (`ai_consent_screen.dart:95`). Tests in `test/presentation/privacy_link_test.dart` cover open, the failure toast, Create account, and 320/1280 at x1/x2. Shots r2/v2-profile-dark-text200 and v2-register-light-text200 show both links at 200% text.
- MEDIUM, release URL default: fixed. `core/config/release_config.dart` requires `https` with a host for both URLs. `main.dart:15-24` runs `ReleaseConfigErrorApp` in kReleaseMode and never starts a release app that can't connect. `tool/check_manifest.dart` has `--api-base-url/--privacy-policy-url` and exits 1. Negative controls cover the emulator default, http, a missing privacy URL and a hostless `https://` (`test/release/check_manifest_test.dart`, `test/core/config/release_config_test.dart`). docs/release.md step 3 is updated.
- MEDIUM, Gemini free tier: fixed. The same sentence appears on /privacy (`PrivacyPolicyPageController.java:57-60`, which adds the paid-tier contrast), /account-deletion (`AccountDeletionPageController.java:54-56`), `docs/privacy-policy.md:35-37`, `docs/store-listing.md:28-30` and the consent screen (`ai_consent_screen.dart:44-47`; r2/v2-consent-light shows it before "Agree"). `AccountDeletionIntegrationTest.java:393` pins the phrase. The paid tier is in the owner checklist (build.md:50), README:340 and docs/release.md:21-23.

### Remaining notes (LOW, non-blocking)
- **LOW** `.github/workflows/ci.yml:91`: CI runs `check_manifest.dart` without the URL flags, so the URL check only runs when the owner runs it by hand (release.md step 3). The runtime guard in `main.dart` covers this. Optional fix: pass the flags from CI vars in a store-build workflow.
- **LOW** Data safety "shared" vs. a paid tier: if the owner moves to a paid tier and claims the service-provider exemption, the Console answer and the free-tier sentence must change together (store-listing.md:25-30 already says so). This is an owner decision.
- The owner-only items from round 1 still apply: console forms, HTTPS hosting, a valid GEMINI_CHAT_MODEL, the Xcode privacy report, and device speech checks.

### Applied Rules
- [all] Privacy policy in the Console and within the app (knowledge/store-google-play.md:49, verified 2026-12-05; store-app-store.md:31 5.1.1(i))
- [all] Comprehensive disclosure of third-party AI data use (store-google-play.md:56; store-app-store.md:38,45 5.1.2(i))
- [all] No broken functionality in the submitted build (Apple 2.1; Play minimum functionality)
- [ios] In-app account deletion still present (store-app-store.md:52)

### Flags for Improvement Cycle
- All store rules were verified 2026-12-05 (9 days ago), so none is past 30 days. Next re-verify is due 2027-01-04.
- Still to do via /improve (carried from round 1): store-google-play.md:10 says "Target API 34", but 36 is current. Add rules for the in-app privacy link, Gemini API tier disclosure, Apple 5.1.2(i) AI disclosure, the Play AI-generated content report flow, export compliance, and a release-URL https guard.

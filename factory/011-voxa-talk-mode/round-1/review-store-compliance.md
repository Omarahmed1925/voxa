VERDICT: CHANGES

### Findings

**MEDIUM (blocking): iOS microphone purpose string no longer true with Talk**
- File: `mobile/ios/Runner/Info.plist:25-26` (`NSMicrophoneUsageDescription`): "uses the microphone only while you tap the mic button". Talk mode opens the mic automatically and re-opens it after each reply, with no tap per turn (build.md AC2, AC5).
- Rule: App Store 5.1.1 purpose strings must describe actual use (knowledge/store-app-store.md). A reviewer who opens Talk will see a mismatch.
- Fix: reword it, for example "Voxa uses the microphone while you tap the mic button or while Talk mode is open, to turn what you say into a message." Do not add or change any permission key. `NSSpeechRecognitionUsageDescription` (line 27-28) is fine as it is.

**LOW: in-app mic rationale and privacy policy wording**
- `mobile/lib/presentation/screens/voice/voice_controls.dart:35`: "listens only while the mic is on" is still true for Talk. Optional: add "or Talk is open".
- `docs/privacy-policy.md:25-29` (Voice): still accurate (no recordings reach Voxa, only text). Optional: add "mic button or Talk" so it matches the store listing.

### Checked, no issue
- No new permission. Android `RECORD_AUDIO` and `INTERNET` are unchanged, and the iOS privacy manifest is untouched.
- `docs/store-listing.md`: the Data safety "Audio" row (declared conservatively, ephemeral, never sent to Voxa), the Apple Audio Data row and review note 3 are consistent with the code.
- `mobile/lib/dev/main_talk_demo.dart:43` throws in release mode. `lib/main.dart` does not import it, and `test/dev/dev_isolation_test.dart` covers the isolation.

### Applied Rules
- [ios] Purpose strings must be accurate (knowledge/store-app-store.md, 5.1.1)
- [all] Disclosures must match actual data practices (knowledge/store-google-play.md)

### Flags for Improvement Cycle
- Both store knowledge files were last verified 2026-12-05 (10 days ago), so they are within the 30-day window.

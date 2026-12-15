VERDICT: PASS

### Findings

No blocking issues. Round-1 blocker resolved.

- `mobile/ios/Runner/Info.plist:25-26` `NSMicrophoneUsageDescription` now reads "...while you tap the mic button or while Talk mode is open...". It matches actual Talk behavior (mic auto-reopens), and it covers 5.1.1 purpose-string accuracy. No permission keys were added or removed in the round-2 or full job diff. Android manifest and the iOS privacy manifest are untouched.
- `mobile/lib/presentation/screens/voice/voice_controls.dart:35` in-app rationale now says "mic is on or Talk is open". It is consistent with the plist.
- `docs/store-listing.md` was updated (2 lines) in the job and is consistent with the plist and rationale.
- `docs/privacy-policy.md` left unchanged: acceptable. The Voice section (lines 25-29) is mode-agnostic: no recordings reach Voxa, only text, and replies are read aloud by the phone. It stays accurate for Talk. Keeping it identical to the backend-served page (AC19/AC20) avoids drift between the two, and the backend is out of scope. Optional follow-up for a later job: mention Talk by name in both copies together.

### Applied Rules
- [ios] Purpose strings must be accurate (knowledge/store-app-store.md, 5.1.1)
- [all] Disclosures must match actual data practices (knowledge/store-google-play.md)

### Flags for Improvement Cycle
- Both store knowledge files last verified 2026-12-05 (10 days ago), within the 30-day window.

DECISION: APPROVE

## APPROVE

### Summary
All 12 acceptance criteria are met and every reviewer that ran passes. Round 2 fixed the one CHANGES verdict (performance MEDIUM). No CHANGES is open.

### Reviews (round 2 is current)
- Code PASS, performance PASS (round 1 CHANGES fixed and verified), ux PASS, ui PASS 88 (visual loop iter-1 PASS 90, threshold 85).
- Security PASS and store-compliance PASS (blocks APPROVE, none open). Both carried over from round 1. Each has diff evidence: the round-2 diff 0402fe0..HEAD touches no manifest, plist, gradle, permission or dependency file and no logging.
- Database SKIPPED in both rounds. That is correct: the diff has no backend files.

### Acceptance criteria (evidence)
- 1-9: `voice_view_model_test` (39), `voice_controls_test` (29), `voice_log_capture_test` with a negative control. Code and ux reviews confirm them. build.md has the 490-test output: format 0 changed, analyze clean, all passing.
- 10: manifest has RECORD_AUDIO and `<queries>`, with no Bluetooth permissions. Both iOS strings are present. `flutter build apk --debug` succeeds (build.md package table).
- 11: 41 real screenshots in `evidence/` (light, dark, 200% text), plus visual/iter-1.md.
- 12: no backend change. `DESIGN_SYSTEM.md` is unchanged. There is no AI call in mobile/.

### Not verified (does not block this development job)
- Real word recognition and audible TTS on a physical device. The emulator got no speech (no-match), and the TTS utterance ran in logcat but could not be heard.
- iOS build: no macOS host. The plist strings, `Permission.speech` and the TTS audio category are untested.
- These are device and release checks. The logic is covered by fakes and adapter tests. Store-compliance classes them as release-deferred. Escalating would not add information that a Windows host can produce.

### Merge conditions (orchestrator)
- 005 is stacked on 004. Merge only after 004 is merged into main, then re-check that 005 is not behind main. Push the 005 branch and get CI green.
- The DESIGN_SYSTEM.md proposals (mic button and voice panel, AppToast large-text action layout, AppDialog `dismissLabel`, composer 56 / ring 68 tokens) do NOT block the merge. The code uses only AppSizes tokens and existing widgets, and the file is unedited. The owner can approve and apply the file edit afterwards. Until then, the DESIGN_SYSTEM.md rows lag the code.

### Carry-forward (non-blocking, from reviewers)
- ux: the "Open settings" toast at 200% text covers about a quarter of the screen. Check its duration, or use an inline status line. Also consider a tooltip like "Stop reading and talk".
- ux: confirm on a device that the final transcript still arrives when `_finish` calls `cancel()`, and that the mic-privacy chip clears.
- ui: top toast placement, low-contrast dark pulse ring, plain empty listening panel, subtle spinner arc, 8dp speaking-strip gap, repeated demo text.
- code: `Curves.easeOutCubic` at `assistant_screen.dart:107` predates this job. `_inBackground` is checked only after `initialize()`. `kotlin.incremental=false` should be revisited when the plugins update.
- Improvement cycle: store-google-play.md says target API 34 but 36 is current. Both store knowledge files lack microphone, speech-recognition and Data safety "voice or sound recordings" rules.

### Release items (add to the release checklist)
1. Play Data safety: decide whether OS-streamed audio counts as "Voice or sound recordings", and declare it.
2. Privacy policy and App Privacy labels: cover speech sent to Apple or Google, plus the existing Gemini sharing. Make no on-device TTS claim.
3. iOS: verify on a Mac that the build works and the prompts show. flutter_tts is CocoaPods-only, and the CocoaPods registry went read-only on 2026-12-02. Add and audit `PrivacyInfo.xcprivacy`. Add the `PERMISSION_MICROPHONE` and `PERMISSION_SPEECH_RECOGNIZER` Podfile macros if needed. Reword the speech string to say the text goes to the Voxa assistant.
4. Physical-device check on Android and iOS: real recognition, audible TTS, and Apple's recognizer limits (about 1 minute and a daily cap) handled gracefully.
5. permission_handler 13.1.1 was published the day it was adopted. Re-check its changelog, or pin 13.0.2, at release.

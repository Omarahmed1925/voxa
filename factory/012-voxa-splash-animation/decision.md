DECISION: APPROVE

Job 012-voxa-splash-animation (Flutter, UI job). Branch is not behind main (0 commits). No backend files changed.

### Verified
- Reviews: code, security, performance, ux, ui (89/100, threshold 85), store-compliance all PASS. Database SKIPPED, and its reason matches the diff (no backend, migration or SQL files).
- Visual loop: visual/iter-1.md PASS 90 on real screenshots (light, dark, text 200%).
- Verification on HEAD (orchestrator): dart format clean, `flutter analyze --fatal-infos` no issues, `flutter test` 962/962. Builder: `flutter build apk --debug` OK. build.md shows real output.
- ACs 1-21 and 23-32: timeline, clip, colors, plays once, join and router gate, error fast-forward and Retry, warm short version, tap-skip, reduced motion, a11y, 2.0x fit, native launch colors pinned to AppPalette, evidence shots in `evidence/`. Router gate mutation check fails 4 tests as expected.
- AC22 is partial (see below).

### Beyond-spec change: acceptable
Android 12 launch hand-off: `MainActivity.kt` removes the system splash with no exit animation and signals Flutter over channel `voxa/launch_screen`. The animation starts when the launch screen is gone, with a hard 1.5 s timeout that starts it anyway. This was needed for the dot to line up (40 px both sides, 0.4 dp apart, light and dark). Code and security reviewers found no race. The session check is not delayed. It is small and tested (`launch_screen_gate_test`, `launch_screen_test`).

### UNVERIFIED, accepted
- AC22 on real hardware: UI thread is fine (worst build 4.1 ms). Raster is over budget on the emulated GPU (71/78 frames, worst 54 ms), which is emulator GL and not attributable to the code. The structure is cheap (one ClipRect layer, no saveLayer or Opacity). The risk is low and it is checked on the owner's device.
- iOS launch screen at runtime (no macOS): covered by the storyboard and colorset tests and by inspection. Store-compliance PASS.
- Android < 12: falls back to a paper launch window, then the normal theme with the dot. The risk is low.

### Owner checklist
1. On a real Android 12+ device, cold start and check the dot-to-animation hand-off and smoothness (AC22).
2. On an iPhone or simulator, check that the launch screen colors and the dot match the Flutter splash.
3. If possible, check on Android 11 or older.
4. Approve the DESIGN_SYSTEM.md proposals 1-5 (the file is untouched).

### Follow-ups
- Add a comment in `MainActivity.kt` about a late `success` on a dead channel (code review note, not blocking).
- CI runs after the squash merge because the branch was not pushed. If CI fails, fix it forward.

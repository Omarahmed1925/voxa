## Implementation Summary (job 012, round 1)
Commits: e16500f (splash + join), 0d8c4bd (native launch), 37fcfee (launch hand-off fix), ce58ffc (demo frames, log test), plus this build.md.

### Files Changed (mobile/)
- `lib/presentation/splash/splash_timeline.dart`: named timeline constants, pure `frameAt(t)` / `SplashFrame`, seeded bars (`Random(7)`).
- `lib/presentation/splash/splash_stage.dart`: `SplashStage` (1 semantics node, 1 RepaintBoundary), `SplashPainter(repaint: progress)`, `SplashRevealClipper` (paint-time clip), measured wordmark width.
- `lib/presentation/splash/launch_screen_gate.dart`: `launchScreenGoneProvider` (channel `voxa/launch_screen`, 1.5 s timeout, null = start now).
- `lib/presentation/screens/splash_screen.dart`: controller, modes full/short/still, fast-forward, tap-skip, `SplashLayout` (window-centered stage, AnimatedSize error).
- `lib/presentation/providers/splash_gate.dart`: `splashReleasedProvider`, `splashPlayedProvider`. `lib/core/router/app_router.dart`: `authRedirect(..., splashReleased)` + refresh.
- `lib/dev/main_splash_demo.dart` (dev only): `SPLASH_T/STEP/FRAMES/ERROR/SCALE/THEME/DEMO`, frame-budget print.
- Android: `values{,-night}/colors.xml`, `values-v31`, `values-night-v31`, `styles.xml` x2, `launch_background.xml` x2, `drawable/splash_dot.xml`, `drawable/splash_window.xml`, `MainActivity.kt`. iOS: `LaunchScreen.storyboard`, `LaunchPaper`/`LaunchDot` colorsets, `LaunchImage.imageset` removed.

### Tests (962 pass; new or updated)
- `splash/splash_timeline_test.dart` (10): AC1-6 at 0/250/720/1560/2100/2400 ms, monotonic flatten, determinism.
- `splash_screen_test.dart` (31, existing cases kept): key frames on a fake clock (draw calls + clip), ready early/late, error fast-forward, Retry, reduced (disableAnimations, reduceMotion, error), tap-skip / tap never navigates / tap after end, warm replay, semantics, ticker after unmount, launch-screen wait.
- `splash/splash_overflow_test.dart` (41): 320/1280 dp x 1.0/2.0 x light/dark x {0, 720, 1560, 2400, error} + fitted stroke width. `splash/launch_screen_gate_test.dart` (4).
- `release/launch_screen_test.dart` (7): native colors equal `AppPalette`, v31 items, storyboard. Router table +1, dev-isolation hook grep +1; harness plays through the splash.
- Mutation check: removing the router gate fails 4 tests (ready early, tap, warm, table).

### Acceptance Criteria (evidence: `evidence/README.md`)
- ✓ 1-9 timeline, clip, colors, plays once: unit + widget tests; key-frame shots light/dark.
- ✓ 10-14 join, provider gate, error fast-forward/slide/Retry, check not delayed (VM unchanged), app page transition.
- ✓ 15-16 warm short version (process = ProviderScope; Android back-exit + relaunch is a new engine = cold), tap-skip.
- ✓ 17-21 reduced motion, a11y, 2.0x fit, perf structure (ClipRect layer, no saveLayer/Opacity; short version uses a paper cover rect), no package.
- ~ 22 profile demo, emulator: 78 frames in 2.4 s, worst build 4.1 ms (UI thread fine), raster 71/78 over 16.7 ms (worst 54 ms): emulator GL emulation, not attributable; real device UNVERIFIED.
- ✓ 23-24 paper launch/normal windows, v31 dot icon. Additions: NormalTheme = paper + dot; MainActivity removes the splash without exit animation and signals Flutter.
- ✓ 26 native vs Flutter dot: 40 px both, 0.4 dp apart, light and dark (`v1-launch-continuity-*`).
- ✓ 25 iOS files (UNVERIFIED at runtime). ✓ 27-30, 32. ✓ 31 shots in `evidence/` (not `shots/`, per orchestrator), sequence from a real screenrecord.

### Review shots (evidence/)
`v1-sequence-playback-light.jpg`, `v1-sequence-playback-dark.jpg`, `v1-launch-continuity-light.jpg`, `v1-splash-error-text200-light.jpg`, `v1-splash-hold-text200-dark.jpg`, `v1-splash-error-dark.jpg`

### UNVERIFIED
- iOS launch screen at runtime (no macOS): checked by `launch_screen_test.dart` and inspection (named colors, 16pt view, `layer.cornerRadius` 8, centered on the view, not the safe area). iOS has no wait: the animation starts at the first frame.
- Android < 12 (no such emulator): paper launch window, then NormalTheme paper + dot, then Flutter's dot.
- AC22 on real hardware.

### DESIGN_SYSTEM.md proposals (file untouched)
1-4 as spec §6: brand-moment motion exception (2400 ms, `splashWrite` Cubic(0.3,0,0.1,1), once per process) and a launch-surfaces row; splash wordmark = displayMedium; no animation package; native colors pinned to AppPalette (test added).
5. Launch hand-off rule: the system splash leaves without an exit animation, and a brand animation starts only when the launch screen is gone (max 1.5 s).

### Interruption log
- ~05:35: the emulator process died during the first Gradle build. Relaunched Pixel_10_Pro_Fold; it booted OPENED, so I set `cmd device_state state 0` (CLOSED, outer display); preflight repeated (Docker 8 up, backend UP).
- Profile demo crashed (`_TypeError`, binding not initialized): fixed. Every `flutter run` I started was stopped.
- End state: real debug app (`lib/main.dart`) reinstalled and reaching Home; font 1.0, night no, wm size/density reset, animation scales 1, fold CLOSED.

### Test output (last lines)
```
Formatted 280 files (0 changed) in 0.85 seconds.
No issues found! (ran in 2.7s)
00:39 +960: .../talk_screen_test.dart: layout (AC18) fits: unavailable and permission at Size(1280.0, 800.0) x1.0
00:39 +961: .../talk_screen_test.dart: layout (AC18) fits: unavailable and permission at Size(1280.0, 800.0) x2.0
00:39 +962: All tests passed!
flutter build apk --debug -t lib/main.dart: ✓ Built build\app\outputs\flutter-apk\app-debug.apk
```

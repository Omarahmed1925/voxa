# Spec 012: Animated splash ("spoken ink")

Flutter UI job, not a release. No backend, API, DB or dependency change. `DESIGN_SYSTEM.md` is NOT edited (proposals in section 6 go into build.md).

## 1. User story
As a user opening Voxa, I see a short brand animation (dot, waveform, ink stroke, "Voxa") that plays like a video and hands off to the app, without making startup slower than the session check needs.

## 2. Timeline (single `AnimationController`, 2400 ms, linear; phases are `Interval`s)
Dot center = screen center. Tokens: paper = `colorScheme.surface`, dot/stroke = `primary`, wordmark = `onSurface`, `displayMedium` (44/48, same role as today's splash, so no size jump on the error layout).

| Phase | ms | What | Curve | Driver |
|---|---|---|---|---|
| 1 Dot live | 0-500 | 16dp dot (r 8) at t=0 exactly as the native screen. A faint ring (primary, alpha 0.3 to 0) expands r 8 to 28 while the dot scales 1 to 1.25 to 1 ("mic goes live") | `AppMotion.standard` | painter |
| 2 Waveform | 400-1300 | Dot opens into 21 round-cap bars (w 3, stride 7, max height 56). Bars grow from 0 with a bell envelope, then oscillate. Dot fades out over the first 150 ms of the phase | `AppMotion.enter` (growth); oscillation is `sin` of timeline time | painter |
| 3 Ink stroke | 1300-1800 | Bar heights ease to 0 and the bars merge into one 3dp round-cap baseline stroke whose width equals the measured wordmark width | `AppMotion.exit` (flatten), `standard` (merge) | painter |
| 4 Wordmark | 1650-2200 | The stroke head sweeps left to right; "Voxa" is revealed behind it by a paint-time clip (stroke y = wordmark vertical center). The stroke then fades (last 150 ms) | proposal `splashWrite` = `Cubic(0.3, 0, 0.1, 1)` | clip + painter |
| 5 Hold | 2200-2400 | Wordmark still, calm beat | none | none |

Total 2400 ms (within the 2.2-2.8 s brief). New curve and the 2400 ms total are proposals (section 6); built as `const`s in a splash-local file, not in `AppMotion`.

Waveform: 21 bars; amplitudes `a[i]` = `bell(i) * seeded(i)` with `Random(7)` (fixed seed, values 0.55-1.0), per-bar phase from the same seed, frequency 2.5 to 3.5 Hz of timeline time. Height = `56 * a[i] * (0.45 + 0.55 * |sin(2*pi*(f*t + phase))|)`. Everything is a pure function of `t in [0,1]`, so tests and screenshots are reproducible.

## 3. Acceptance criteria
Timeline and rendering
1. `SplashFrame frameAt(double t)` (pure, in `presentation/splash/`) returns per-phase progress, bar heights, ring, dot, stroke and reveal values; same `t` gives identical output on every call and run.
2. At t=0 the painted frame is the dot only (r 8, primary, at screen center, paper background, no ring, no bars, no text visible).
3. At t=0.30 (720 ms) the frame has 21 bars, each height in (0, 56], with at least 5 distinct heights, and no dot.
4. At t=0.65 (1560 ms) bar heights are between 0 and their 1300 ms values, shrinking monotonically, and the stroke spans the wordmark width.
5. At t=0.88 (2100 ms) the wordmark reveal fraction is strictly between 0 and 1; at t>=0.92 (2200 ms) it is 1 and the stroke alpha is 0.
6. At t=1 only the wordmark remains (static, centered, `onSurface`); no bars, ring or stroke.
7. Wordmark text is laid out once per theme or text-scale change, not per frame (reveal is a clip, not a width change). The stroke width reads that measured width.
8. Colors come only from `colorScheme` (no hard-coded hex in Dart). Light and dark are both designed: dark uses graphite paper and periwinkle dot.
9. The animation plays once: no loop; the controller is disposed with the screen (test: no pending tickers after unmount).

Ready/animation join
10. Navigation happens at `max(animation end, session ready)`. Ready earlier than 2400 ms: the animation finishes, then the router moves on. Ready later: the finished wordmark holds (no spinner, no "Connecting..." text) until ready.
11. Mechanism: `splashReleasedProvider` (bool, default false). The screen sets it true when the animation is complete (or skipped or reduced); `authRedirect` takes a `splashReleased` argument and, for `Authenticated` and `Unauthenticated` at the splash location, returns null while it is false. The router refreshes when it flips. All other `authRedirect` outcomes are unchanged and existing redirect tests keep passing (default arg keeps old behavior for non-splash locations).
12. Error: if the check fails before the animation ends, the controller fast-forwards to the end over `AppMotion.short` (no waiting for the full 2400 ms). The existing error view (`StateView.error`, `SplashScreen.errorTitle`, message mapping, Retry with no auto-retry) shows below the wordmark; the wordmark slides up to make room over `AppMotion.medium`. Retry shows no spinner row: the wordmark returns to center and the error view disappears; success then hands off at once (the animation already played).
13. The splash never delays the session check: the view-model starts in parallel with the first frame (unchanged), and no code waits for the animation before starting it.
14. Hand-off uses the app's existing page transition (shared-axis, fade when reduced); no custom navigation transition is added.

Warm start, skip
15. Decision: the full animation plays on every cold start (process start). If the splash is rebuilt in the same process (activity recreation, `splashPlayedProvider` already true), the short version plays: wordmark fades in over `AppMotion.long`, no dot/waveform. Justification: a per-user "returning" shortcut needs new persistence and the check is the common path; a process-level flag costs nothing.
16. Tap anywhere on the splash while animating jumps the controller to the end (then the join rules apply). Tap after the end does nothing. There is no visible skip button, and a tap never navigates directly.

Reduced motion
17. With `AppMotion.reduced(context)` true: first frame is the final frame (static wordmark, no controller ticking, no painter), `splashReleased` is set immediately, and navigation happens as soon as ready (no minimum). Error state still works.

Accessibility
18. Exactly one semantics node for the animation: label "Voxa" (`header: false`), children excluded (`ExcludeSemantics` on painter and text). No live region, no announcements during the animation. The error view keeps its own live-region semantics.
19. At text scale 2.0 the wordmark fits at 320dp without overflow (`FittedBox(scaleDown)` around the wordmark; the stroke width follows the fitted width). Waveform width (143dp) fits at 320dp and 1280dp; max content width not applied to the stage.

Performance
20. Animated content sits in one `RepaintBoundary`; painter is a `CustomPainter(repaint: controller)` with `shouldRepaint` limited to theme colors; no `setState`, no `AnimatedBuilder` rebuilding the widget tree, no `saveLayer`/`Opacity` per frame, no `ImageFilter`. Paint objects are reused; per-frame work is O(21).
21. No work on startup beyond today's: no asset or font load added, no new package (animations are `AnimationController` + `CustomPainter`; `flutter_animate`, Lottie, Rive and video are not used per DESIGN_SYSTEM.md section 10).
22. Profile or debug trace on the emulator shows no dropped frames in the first 2.4 s attributable to the splash (record in build.md; best effort on emulator).

Native launch continuity
23. Android (all API levels): `LaunchTheme` in `values` and `values-night` use a window background color `@color/splash_paper` (`#F8F6F1` / `#141311`, from `AppPalette`); both `launch_background.xml` (drawable and drawable-v21) drop the white fill and use it. `NormalTheme` background also uses it. No white or black flash at launch in light or dark.
24. Android 12+ (add `values-v31` and `values-night-v31`): `windowSplashScreenBackground` = `@color/splash_paper`; `windowSplashScreenAnimatedIcon` = a vector drawable of only the dot (light `#2B35C8`, night `#B4B9FF`, 16dp diameter on the 288dp icon canvas so the system 1:1 icon equals the Flutter dot); no icon background; `windowSplashScreenAnimationDuration` 0. Pre-12 devices show the paper window with no dot (the first Flutter frame is still dot-only on paper, so there is no jump).
25. iOS: `LaunchScreen.storyboard` background becomes a named color `LaunchPaper` (light `#F8F6F1`, dark `#141311`, in `Assets.xcassets`) and the `LaunchImage` view is replaced by a 16x16pt centered view with corner radius 8 and named color `LaunchDot` (light `#2B35C8`, dark `#B4B9FF`). Old `LaunchImage` assets removed. Verified by build/inspection when a macOS runner is unavailable; state this in build.md.
26. Native dot center and the first Flutter frame's dot center are both the window center (the stage is not inside `SafeArea`). Emulator evidence compares the last native frame and Flutter frame 0 (light and dark): same background, same dot position and size within 1dp.

Tests and evidence
27. Unit: `frameAt` cases for AC 1-6. Widget (fake clock via `tester.pump(Duration)` at 0, 720, 1560, 2100, 2400 ms): painter frame values and the clip fraction match AC 2-6; unmount leaves no tickers.
28. Widget join tests: ready early (router waits until 2400 ms, then Home/Login), ready late (holds the wordmark, no `CircularProgressIndicator`, navigates at ready), error before the end (fast-forward, error text and Retry shown), Retry then success, reduced motion (`MediaQuery(disableAnimations: true)` and `reduceMotion: true`: immediate hand-off), tap-to-skip, warm replay (short version). The existing `splash_screen_test.dart` cases are updated, not deleted; "Connecting..." assertions are replaced by the no-spinner assertion.
29. Overflow matrix: 320 and 1280dp, text scale 1.0 and 2.0, light and dark, at t=0, mid-waveform, and end, plus the error state: no overflow exceptions.
30. Debug-only demo entry `lib/dev/main_splash_demo.dart` (never imported by `lib/main.dart`, enforced like the specimen test): `--dart-define=SPLASH_T=<ms>` freezes the timeline at that time, `SPLASH_SCALE=<x>` slows playback (default 1), `SPLASH_THEME=light|dark`. Release and `lib/main.dart` contain no such hook (grep test).
31. Evidence in `factory/012-voxa-splash-animation/shots/`: key frames (dot 250 ms, waveform 720, stroke 1560, wordmark 2400) in light and dark from the demo entry on the emulator; a sequence of at least 12 frames at 200 ms steps (frozen-time captures, or `adb screenrecord` converted with ffmpeg if available) in light and dark; native-launch-to-first-frame pairs (AC 26); one error state; one 2.0x text shot. Visual loop per `visual-review.md` section 3A; reviewer-ui passes at >= 85.
32. `cd mobile && flutter analyze && flutter test` pass. Logs contain no user content (the splash logs nothing new).

## 4. Key technical decisions
- Painter plus clip, not widgets: 21 bars and one stroke are cheaper and exact as one `CustomPainter`; the text is a normal `Text` (font, scaling, semantics) clipped at paint time.
- The ready gate lives in the router redirect (one provider) so the existing `AuthState` flow and tests stay valid; the view-model is unchanged except no change at all is required.
- Dot remains the shared element across native and Flutter, which is why phase 1 starts as a still dot: any logo jump is impossible.
- Seeded values (no `Random()` at runtime except the fixed seed) keep golden-free tests and screenshots deterministic.

## 5. Out of scope
Backend or API changes; a persisted "returning user" flag; sound or haptics; Lottie, Rive, video, `flutter_animate` or any new package; Android adaptive-icon or app-icon changes; iOS dark app icon; changes to Home/Login transitions; editing `DESIGN_SYSTEM.md`; localization of the wordmark.

## 6. Proposals for build.md (owner decides; DESIGN_SYSTEM.md untouched)
1. Motion section: add a "brand moment" exception for the splash (2400 ms, `splashWrite` curve, once per process), and a launch-surfaces row (`splash_paper`, `LaunchPaper`, dot 16dp).
2. Typography: record that the splash wordmark uses `displayMedium`.
3. Packages: confirm "no animation package; custom painter for brand moments".
4. Keep `AppPalette` as the single source for the native colors: add a test that `colors.xml` and the xcassets hexes equal `AppPalette` light/dark surface and primary.

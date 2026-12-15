# Request: animated splash ("spoken ink")

Factory: flutter-factory. Release: no. UI job: yes (visual loop required).
Source: owner request 2026-12-15: "the splash screen i want sth animated that's related to the app, an animation that plays like a video". Owner delegated design decisions to the orchestrator; DESIGN_SYSTEM.md stays unedited (proposals in build.md for the owner).
Builds on main (Talk mode merged). Read: docs/voxa-spec.md, mobile/DESIGN_SYSTEM.md (identity "spoken ink", motion §6, typography — display serif for brand moments such as the splash "Voxa"), mobile/lib/presentation/screens/splash_screen.dart and splash_view_model.dart, android res styles (launch theme), iOS LaunchScreen.

Concept (chosen by the orchestrator):
- A short, timeline-driven brand animation (~2.2–2.8 s) that plays once like a video: (1) a small ultramarine dot on paper pulses like a mic going live; (2) it opens into a voice waveform (bars rising and falling as if someone speaks); (3) the waveform sweeps flat into an ink stroke that resolves into the "Voxa" wordmark (display serif) — speech becoming words; (4) hand-off to the app (cross-fade into Home/Login, consistent with the app's page transition).
- Implemented in code (AnimationController timeline + CustomPainter / implicit widgets, tokens from the theme): crisp at any size, light and dark designed, no video file, no new package unless the spec justifies it under the packages policy.

Rules:
- Never slows startup: the session check runs in parallel; navigation happens at max(animation end, ready). If ready arrives much later, the wordmark holds calmly (no spinner); the existing splash error/retry state keeps working.
- Warm starts or a returning user may get a shortened version; decide and justify in the spec.
- Native launch screen (Android launch theme + Android 12+ splash API, iOS LaunchScreen) matches the first animation frame (paper background, no white/black flash, no logo jump) in light and dark.
- Reduced motion (disableAnimations / reduceMotion): static wordmark, immediate hand-off.
- Accessibility: one semantics label ("Voxa"), no announcements spam; tap does nothing harmful (optionally skips).
- Performance: RepaintBoundary, no jank on first frames (no heavy work on the UI thread during the animation), controllers disposed.
- Tests: timeline/state tests with a fake clock (ready early, ready late, error, reduced motion), golden-free widget checks at key frames, overflow at 320/1280dp and text 2.0, light/dark.
- Evidence: real emulator screenshots of key frames (dot, waveform, ink stroke, wordmark) in light and dark, plus a short frame sequence (or screen recording converted to frames) showing it plays smoothly; native launch → first frame continuity.
- Constraints as earlier jobs: no content in logs, factory rules, squash merge, DESIGN_SYSTEM.md not edited.
- Environment preflight (Docker, stack, emulator) before build and on every resume.
- After merge the orchestrator updates playbook/ (design.md, flutter.md) with generic lessons about animated splash screens.

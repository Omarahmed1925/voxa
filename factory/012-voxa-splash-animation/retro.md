# Retro: Job 012-voxa-splash-animation

**Date**: 2026-12-15 | **Result**: APPROVED | **Rework rounds**: 0 (trigger: every 3rd merged job, 12th merge)

## Attempted
Animated "spoken ink" splash (Flutter, UI job): timeline, clip, join with router/session gate, error fast-forward, warm short version, tap-skip, reduced motion, a11y, native launch colors pinned to AppPalette. 32 ACs, no backend change.

## Review Summary
- Round 1: code, security, performance, ux, store-compliance PASS; ui 89/100 (threshold 85); database skipped (reason matched diff).
- Visual loop: iter-1 PASS 90 on real screenshots (light, dark, text 200%).
- Orchestrator checks: format clean, analyze --fatal-infos clean, 962/962 tests; router-gate mutation check fails 4 tests as expected.

## What Went Wrong
1. AC22 (frame timing) is only partly verified: UI thread fine (worst build 4.1 ms), raster over budget on the emulated GPU (71/78 frames, worst 54 ms). Not attributable to code, but unproven on hardware.
2. The emulator process died once mid-build; the builder relaunched it. Emulator instability again.
3. The spec did not anticipate the Android 12 system-splash overlap. The builder found it from its own screen recordings and added a `MainActivity.kt` hand-off (channel `voxa/launch_screen`, 1.5 s timeout). Accepted as beyond-spec.
4. After job 011 a demo build was left on the emulator, looping against the backend, and the app looked hung to the owner.

## What Went Right
- Zero rework and a first-iteration visual pass. The detailed spec (timeline table, deterministic frames) is the likely cause.
- The clean-device rule added to the builder prompt was followed.
- Routing worked (database skipped with a matching reason). The mutation check showed the tests guard the router gate.
- Decision lists owner checks and follow-ups explicitly (MainActivity late-`success` comment; CI after squash).

## Patterns Across Jobs
- Device-only behaviour UNVERIFIED: 011 (audio, echo, iOS) and 012 (raster, iOS launch screen, Android < 12). 2 jobs, so an improve candidate. Target: `.claude/skills/flutter-factory/SKILL.md`. Scope: the spec's AC list should mark which ACs are emulator-verifiable, and the decision should carry the owner device checklist.
- Emulator or environment instability: 012, plus the demo-build leftover from 011. Target: `.claude/skills/flutter-factory/SKILL.md` builder prompt. Scope: make the clean-device rule and an emulator-relaunch step standard.
- Detailed specs (timeline tables, deterministic frames) correlate with a first-pass visual PASS. Target: `.claude/skills/flutter/visual-review.md`. Scope: possible spec template for animation jobs. One data point only.

## Candidate Lessons
1. Add the clean-device rule to the standard Flutter builder prompt (see above).
2. Should specs for launch or native-surface changes include a platform-matrix check (Android 12 splash, iOS storyboard)?

## Metrics
- Rework rounds: 0. Blocking findings: 0. Visual iterations: 1 (PASS 90). Tests: 962. Unverified (accepted): 3 items.
- Owner checklist pending: Android 12+ cold start, iOS launch colors, Android 11 or older, DESIGN_SYSTEM.md proposals 1-5.

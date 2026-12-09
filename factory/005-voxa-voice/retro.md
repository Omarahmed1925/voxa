# Retro: Job 005-voxa-voice (written late, owed at merge)

**Date**: 2026-12-09 (merged 2026-12-07, ccc9e77) | **Result**: APPROVED | **Rework rounds**: 1 (round 1 -> round 2 -> approve) | **Trigger**: rework round (retro was skipped at merge)

## Attempted
Voice input (speech_to_text) and TTS read-aloud in the assistant screen. Spec AC1-12, stacked on 004. Visual loop passed at iteration 1 (UI 90, then 88 in review, threshold 85). Tests: 490 pass, analyze clean.

## Review summary
- Round 1: Code PASS, Security PASS, Store-compliance PASS, UX PASS, UI PASS, Database SKIPPED, **Performance CHANGES**.
- Round 2 (code + CHANGES reviewers rerun): all PASS. Security and store carried over with diff evidence.

## What went wrong
1. Only blocking issue: MEDIUM whole screen rebuilt on every partial transcript (`ref.watch(voiceProvider)` with no `select`). LOW: no RepaintBoundary on the pulsing mic. Cause: high-frequency state (partials) put in one broad provider. The rule "scope rebuilds with select" in flutter-conventions Performance existed and was missed.
2. Job interrupted once by an API rate limit and resumed. Lost time, no quality effect. Same class as the 006 builder stall (environment or quota not handled up front).
3. Real word recognition, audible TTS and the iOS build were never verified (emulator had no speech input, no macOS host). Accepted as release-deferred.
4. The retro was skipped at merge although a rework round happened.

## What went right
- Performance reviewer named the file, line and fix. The rework was small and a rebuild-scope test (`debugOnRebuildDirtyWidget`) proved it.
- Round 2 scope was limited to the CHANGES reviewers plus code. Security and store passes were carried over with diff evidence.
- 41 real screenshots (light, dark, 200% text). No hard-coded colours.

## Patterns repeating across jobs (improve candidates)
1. **Unverified-on-device items accepted as "environment limits"**: 001, 002, 003, 005 (006 partly). Now 4 jobs. Target: `visual-review.md` and the reviewer-ux/ui agents. Question: should the release checklist, not the retro, own these items?
2. **Store knowledge files stale or missing rules**: 001 (API 34 vs 36), 002 (same, 11 flags), 005 (API 34 still; no microphone, speech-recognition or "voice or sound recordings" Data safety rules). 3 jobs and still queued. Target: `knowledge/store-google-play.md`, `knowledge/store-app-store.md`. Strongest candidate.
3. **Stalls from environment or quota not checked up front** (Docker, emulator, rate limit): 001, 002, 005, 006. Target: factory and flutter-factory SKILL.md preflight, plus resume notes in build.md (003 candidate 5).
4. **Top-anchored AppToast covers content at 200% text**: 005 UX and UI both noted it. Same family as 003's overlap-at-text-scale rule. Target: `.claude/skills/flutter/ui-system.md`, owner approval for DESIGN_SYSTEM.md.
5. **Non-blocking items raised by 2+ reviewers are not promoted** (003 candidate 1, 006 shared-lock x3, 005 toast x2). Target: reviewer and decide rules.
6. **Retro skipped despite trigger**: 004 and 005 had no retro. Target: flutter-factory SKILL.md merge step should check retro-log and the rework flag.
7. **Rebuild scoping**: first occurrence. Candidate for a perf checklist line in flutter-conventions: "high-frequency state (partials, streams, timers) must not be watched whole by a screen."

## Open items (carry-forward)
DESIGN_SYSTEM.md proposals (mic, voice panel, toast layout, tokens) await owner approval. Release checklist: Play Data safety, privacy policy and App Privacy labels, iOS PrivacyInfo and CocoaPods read-only registry, device checks, permission_handler 13.1.1 pin.

## Questions
- Was the rate-limit interruption recorded in build.md? Is there a place for it?
- Should the select rule be enforced by a lint or a test template instead of a reviewer?

## Metrics
Rework rounds 1; blocking findings 1 (plus 1 LOW); non-blocking about 15; visual iterations 1; resumes 1; tests 490.

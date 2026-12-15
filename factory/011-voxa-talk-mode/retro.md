# Retro: Job 011-voxa-talk-mode

**Date**: 2026-12-15 | **Result**: APPROVED | **Rework rounds**: 1 (trigger: rework round)

## Attempted
Hands-free Talk mode (Flutter, UI job): auto mic, TTS replies sentence by sentence, barge-in, Stop, turn limit. 20 ACs, no backend change.

## Review Summary
- Round 1: code, security, performance PASS; database skipped. Store-compliance CHANGES (MEDIUM): the iOS `NSMicrophoneUsageDescription` said "only while you tap the mic button", which Talk makes false (5.1.1). The UX verdict was recorded verbatim by the orchestrator because the agent never wrote its file.
- Visual loop: iter-1 FIX (84), iter-2 PASS (88, threshold 85).
- Round 2: all reviewers reran because the builder touched every area. All PASS (ui 89). Database skipped.

## What Went Wrong
1. Stale disclosure: the mic purpose string was not updated when behaviour changed. Same family as the store-knowledge gaps in 010. Lesson candidate: a behaviour change to a permission-gated feature should prompt a check of the purpose string, in-app rationale, privacy policy and store listing.
2. The spec-writer found that the backend does not store a reply on disconnect, contradicting the request's assumption. The spec designed around it. Question: should request assumptions about backend behaviour be verified before the request is accepted?
3. UI and UX reviewers each opened only about 6-8 screenshots and noted the coverage gap themselves. iter-2 did not re-check the error, limit, interrupted or unavailable states.
4. The UX reviewer did not write its review file, so the orchestrator had to record it.
5. Round 2 reran every reviewer, which cost time. The rerun rule is "CHANGES reviewers plus code", but the builder's wide touch set overrode it.

## What Went Right
- Routing worked: the database reviewer was skipped in both rounds with a matching reason.
- Store-compliance caught the disclosure drift before release, and only one blocker came out of round 1.
- The builder hit context compaction once and resumed cleanly.
- 102 new tests, including fail-without-fix checks and a log-capture negative control. Final: analyze clean, 877/877 tests.
- Emulator screenshots covered light, dark, 200% text, 320dp and fold.

## Patterns Across Jobs
- Store/disclosure knowledge gaps: 010 and 011 (2 jobs, so an improve candidate). Target: `knowledge/store-app-store.md` and the store-compliance reviewer checklist. Scope: purpose strings and privacy text must be re-checked whenever a feature changes when or how a permission is used.
- Device-only behaviour left UNVERIFIED (audio, echo, iOS). Check the earlier voice job (005) before treating this as a pattern.
- Screenshot coverage limits in reviewers. Target: `.claude/skills/flutter/visual-review.md`. Scope: require a screenshot index and a stated per-state coverage list.

## Candidate Lessons
1. Spec step: verify backend assumptions in the request against code (`.claude/skills/flutter-factory/SKILL.md`).
2. Orchestrator: check that each reviewer file exists before the round closes, and re-spawn if one is missing.
3. Round-2 scope: decide whether a builder that touches every area should trigger a full rerun, or only the CHANGES reviewers plus code.

## Metrics
- Rework rounds: 1. Round-1 blocking findings: 1 (store), plus 1 visual FIX at iter-1. Fixed: all. Remaining: 0 blocking.
- Follow-up: the privacy-policy "mic button or Talk" wording is deferred.
- Owner device checklist pending (Android and iOS).

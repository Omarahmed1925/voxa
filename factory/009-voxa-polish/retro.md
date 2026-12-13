# Retro: Job 009-voxa-polish

**Date**: 2026-12-13 | **Result**: APPROVE expected (round 2 all PASS; db/perf/ux/ui carried over) | **Rework rounds**: 1 | **Trigger**: rework round

## Attempted
Final dev stage: spec acceptance audit, CI, README, tests, polish, store prep (iOS 15 target, privacy manifest, Android backup rules). Small UI job; visual loop ran.

## Review summary
- Round 1: store-compliance CHANGES (MEDIUM). Code, security, database, performance, ux, ui PASS. Round 2: all PASS, 4 carried over.
- Blocking item: `ios/Flutter/AppFrameworkInfo.plist` MinimumOSVersion left at 13.0 while pbxproj and Podfile moved to 15.0. The release_config test did not cover that file, so "everywhere" in AC 19(b) was unenforced.
- Reviewer also listed 6 release-scope gaps (export compliance, ATS, Gemini consent wording, UGC report/block, queries entry, Data Safety audio).

## What went wrong
1. **Login lockout churn at build time.** The commit security review flagged it 3 times (per-email hard lock, per-(email, source) lock plus email ceiling, distinct-network ceiling plus known-good sources, total-failures cap added back). The orchestrator froze the design after the third. Same as 008's 5-iteration throttle churn.
2. **Builder stopped twice**: API 5-hour limit, then Docker and emulator down after the break (orchestrator restarted them). The spec's preflight rule did not prevent the second stop.
3. **Partial config change**: a target moved in 3 of 4 places; checked by a test that listed only 3.
4. **Process slips**: round-1 reviewer-ui doubled as visual-loop iteration 1 (score 90, a time saving, not independent). The orchestrator wrote 4 carried-over review files to the wrong folder and caught it before the decision.

## What went right
- Store-compliance caught the plist mismatch by cross-checking files. Its other checks (backup rules, permissions, privacy manifest) were verified against plugin sources.
- Fresh suites: backend 433/0, mobile 708.
- Spec rule "carried once means fix or list" and the preflight rule were in place; no environment item was carried as an "environment limit".

## Patterns across jobs (2+ -> improve candidates)
1. **Auth lockout/throttle redesign loop** (008 x5, 009 x3). Target: knowledge/security.md plus the factory SKILL.md. Write the lockout threat model (bypass vs DoS trade-off) in the spec before build; stop after 2 same-class flags and escalate the design. Already proposed in 008; now 2 jobs.
2. **Builder interrupted by rate limit or down environment** (003, 006, 007, 008, 009). Target: factory SKILL.md and flutter-factory SKILL.md. Checkpoint commits; re-run preflight on every resume, not only at start.
3. **Store knowledge lacks iOS deployment-target consistency, Android backup exclusion, export compliance** (flagged here; not yet in 2 jobs, so no candidate).

## Questions
- Should the visual loop's iteration 1 be independent of the round-1 reviewer-ui?
- Should orchestrator-written carry-over files be created by a script to avoid wrong paths?

## Metrics
Rework rounds 1; blocking findings 1 (MEDIUM, fixed); commit-review flags 3 (lockout); builder stops 2; orchestrator slips 1 (caught); tests backend 433/0, mobile 708.

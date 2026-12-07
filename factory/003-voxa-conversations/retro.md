# Retro: Job 003-voxa-conversations (backend CRUD + design foundation + Home)

**Date**: 2026-12-07 | **Result**: APPROVE (round 1, 7/7 PASS; merge pending CI) | **Rework rounds**: 0 formal; 2 visual-loop iterations (88 FIX -> 93 PASS)
**Trigger**: every-3rd-merged-job rule. First job using the visual loop and the design-direction gate.

## What went well
- Visual loop caught what code review would not: footer-loading dark/text200 shots showed the error footer (iter-1 blocking), FAB over the centered column at expanded width, Splash error off-system, dialog inset shrinking at 200% text, icons not scaling. All fixed in iter-2 with before/after shots. Six specimen-1 defects were also closed.
- Owner gate on direction (design/direction.md) plus a specimen review before feature screens meant no design rework after build.
- Security/DB/perf reviews were thorough: owner scoping, 404 on foreign ids, log-capture tests with negative controls (the 002 carry-forward was applied).
- Round-1 reviews cited screenshots by filename, so claims were checkable.

## What went wrong
1. Re-scope mid-job: builder was stopped by the owner and re-specced as a design-foundation job (spec has two versions). Request.md said "use the existing theme; do not redesign", which conflicted with what the owner wanted.
2. A usage-limit interruption mid-build; recovery cost is not recorded in build.md.
3. Builder report attributed a widget-location instruction to a "mid-run instruction" that came from the owner directly. Provenance of instructions was blurred.
4. Evidence hygiene: wrong or stale shots survived until the visual reviewer opened them (iter-1 #1, iter-2 #7, UX #4: no v2 loaded-text200 after the icon fix). The builder does not verify that a shot shows the state its filename claims.
5. FAB overlap with list content was flagged non-blocking by three reviewers (UI, UX, visual iter-2) and still shipped as carry-forward #1. Findings repeated across reviewers without being fixed in-job.
6. UX reviewer opened only 4 screenshots and leaned on the visual loop; coverage of UX criteria came from another reviewer's artifact.
7. CI had not run at decision time (branch unpushed); same gap as 001 (no remote).

## Patterns across jobs (2+ rule)
- Evidence/verification gaps accepted as "environment limits": 001 (CI, dark theme on device, zero-edit compose), 002 (see its retro), 003 (CI, stale shots). Seen in 3 of 3 jobs.
- Knowledge base missing a rule a reviewer needed: 001 (7 store-file defects), 003 (font licence attribution). 2 jobs.
- Stage-2 code left off the new system (SubmitButton, TextStyle literal) is carried forward again; the same carry-forward style appears in 001 and 002.
- Request/spec mismatch with owner intent at job start: 001 (missing spec doc, no git repo), 003 (re-spec). 2 jobs.

## Candidate /improve topics
1. Non-blocking finding raised by 2+ reviewers should auto-promote to a blocking item or be fixed in-job (target: reviewer agent files, decide rules).
2. Builder evidence self-check: each shot's content matches its filename/state; recapture shots predating a fix that claims to affect them (target: visual-review.md).
3. Floating-action overlap rule: list bottom padding = FAB height + margin at every width and text scale (target: flutter skill ui-system.md).
4. Reviewer coverage floor: reviewer must open the shots for each AC it signs off, not delegate wholesale (target: reviewer-ux/ui agents).
5. Instruction provenance and interruption logging in build.md (owner vs orchestrator vs mid-run) (target: builder agent).
6. Add OFL/font licence attribution rule (target: knowledge/store-*.md or swe-conventions.md).
7. Pre-flight check that request constraints don't contradict owner direction before spec (target: factory skill).

## Metrics
Reviewers: 7 (all PASS). Visual iterations: 2 of max 4. Tests: backend 165, mobile 359, analyze clean. Carry-forward items: 13. Open questions: did the re-spec cost more than a correct first spec? Does CI pass post-push?

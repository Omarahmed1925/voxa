# Retro: Job 006-voxa-streaming

**Date**: 2026-12-08 | **Result**: APPROVED | **Rework rounds**: 0 (round 1 all PASS) | **Trigger**: every 3rd merged job

## Attempted
Streaming chat (SSE backend, Flutter stream UI, V5 client_message_id migration). Spec AC1-24. Visual loop passed at iteration 1 (UI 88/100, threshold 85). Store-compliance skipped (no manifest/permission/auth/payment files).

## Review summary (round 1)
Code, Security, Database, Performance, UX, UI: PASS. Store-compliance: skipped (valid). Backend 269 tests and mobile 531 tests pass (from build.md).

## What went wrong
1. Builder stalled once mid-job when Docker and the emulator were down, and was resumed. Cause: environment preflight not checked before build. Lost time, not quality.
2. Shared timer-thread lock (heartbeat and deadline share one thread and a blocking send) was flagged independently by 3 reviewers. Non-blocking, carried forward, not fixed.
3. UI/UX non-blocking: countdown text low contrast (2 reviewers), composer stays enabled with an unresolved interrupted turn, caret at 200% text scale unverified.
4. Reviewer gaps: code reviewer did not re-run the suites (relied on build.md); UX reviewer did not open the dark and done screenshots.

## What went right
- Research's three must-handle findings (whole-body read timeout, ASYNC dispatch security, dio stream error bodies) were all implemented and confirmed by reviewers. Research-before-build paid off.
- Zero rework; visual loop passed first iteration.
- DESIGN_SYSTEM.md was correctly left unedited (needs owner approval).

## Cross-job patterns
- Only 001 and 002 are in retro-log.md. No retro.md for 004 or 005 was found in F:/p/voxa/factory/, so no cross-job comparison was possible. Recurrence for the items above is unconfirmed.

## Candidate lessons
1. Process (factory/flutter-factory SKILL.md, builder preflight): check Docker/emulator availability before build and fail fast. Scope: jobs needing the full stack. Evidence: 1 job.
2. Rule (knowledge/backend-performance.md): don't run blocking I/O on a shared scheduler thread; use a pool or a per-stream timeout. Scope: SSE/streaming. Evidence: 3 reviewers, 1 job.
3. Rule (.claude/skills/flutter/ui-system.md): informational/secondary text such as countdowns must meet 4.5:1 contrast. Evidence: UI and UX in this job. Check whether the rule exists and was missed.
4. Reviewer agents (code, UX): require stating which artifacts were not inspected, or re-run tests. Evidence: 2 gaps noted.

## Open items (carry-forward)
Per-user concurrent stream cap (stage 8); DESIGN_SYSTEM.md proposal (`streamCaretWidth`, "reply interrupted" state) needs owner approval; max-concurrent 32 vs Hikari pool 10.

## Questions
- Should the interrupted-turn composer behavior be a spec decision?
- Do retros for 004/005 exist elsewhere, or were they skipped by the rule?

## Metrics
Rework rounds 0; blocking findings 0; non-blocking about 10; builder resumes 1; visual iterations 1.

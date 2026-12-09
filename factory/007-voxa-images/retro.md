# Retro: Job 007-voxa-images

**Date**: 2026-12-09 | **Result**: APPROVE (round 2 all PASS; decision.md not read, may be in progress) | **Rework rounds**: 1 (round 1 -> round 2) | **Trigger**: rework round

## Attempted
Image generation in chat (intent classify, /assist/stream, images table V6, gallery and viewer UI). Spec AC1-28. Visual loop ran (visual/iter-1.md).

## Review summary
- Round 1: code CHANGES; security, database, performance, ux, ui and store-compliance PASS (several with non-blocking items).
- Round 2: all PASS; database and store carried over.
- Blocking: AC28 ("image is stored even when the client is gone"). `cancel()` ran `task.cancel(true)` on disconnect, interrupting `generateImage`, so the paid image was dropped. The javadoc and build.md claimed the opposite. The only test, `AssistServiceTest`, called the producer with a mock, so no real interrupt happened. `ImageFlowIntegrationTest` had no disconnect case.
- Fix: uninterruptible paid-work pool plus a real-HTTP disconnect test. Round 1 also raised a 120 s deadline vs worst-case turn (about 150 s) and missing client diagnostics, both YELLOW.
- 5 non-blocking UI items (raised by 2-3 reviewers each) were fixed in round 2, not carried forward: hint, viewer contrast, skeletons, decode size, diagnostics.

## What went wrong
1. AC claimed by a mocked test and failing on the real path. Same shape as 004 (vacuous mocked-provider log test).
2. Spec migration number collided with 006's V5. The orchestrator corrected it to V6. Cause: the spec was written without checking the latest migration.
3. Environment: builder hit an API rate limit and was resumed. Docker Desktop crashed and Windows reserved port 5433, worked around with POSTGRES_HOST_PORT=5541. 006 also had a builder stall from a down environment.
4. The code reviewer did not re-run tests in round 1 (relied on build.md). The finding came from code reading. Same gap as 004 and 006.

## What went right
- The code reviewer traced the real interrupt path and proposed the fix and the test shape.
- Fixing the repeated non-blocking UI items in-job broke the 003/004/006 carry-forward pattern.
- Cheap round 2: carry-over for database and store. Visual loop and screenshots (v1, v2) were used.

## Patterns across jobs (2+ -> improve candidates)
1. **Claimed by mock, fails on the real path** (004, 007; also 002 log tests). Candidate: knowledge/swe-conventions.md plus the spec template. For any AC about behaviour under disconnect, timeout, interrupt or logging, require an integration test over the real transport, and the reviewer checks that the test would fail without the fix. Scope: streaming, SSE, paid or irreversible work.
2. **Repeated non-blocking findings** (003, 004, 006, 007). Candidate: reviewer agents and the decide step. Promote any finding raised by 2+ reviewers, or already carried once, to fix-in-job. 007 shows it works.
3. **Shared or interruptible thread issues in streaming** (006 timer lock, 007 interrupt). Candidate: knowledge/backend-performance.md. Do not interrupt paid, non-idempotent work on disconnect. Do not block on a shared scheduler thread. Give each producer its own deadline.
4. **Code reviewer does not re-run tests** (004, 006, 007). Candidate: reviewer-code agent. Require a statement of what was not run.
5. **Environment preflight** (006, 007: Docker, ports, rate limit). Candidate: factory SKILL.md. Check Docker and port availability before build, and use a configurable host port.
6. **Spec migration numbering** (007). Candidate: spec-writer step. Read the highest migration on main and in open worktrees.

## Questions
- Should the spec template require a "real-path test" line per AC about failure modes?
- Is the 120 s stream deadline decision (assist deadline or classify cap) recorded in the knowledge base?

## Metrics
Rework rounds 1; blocking findings 1 RED (plus 2 YELLOW fixed); non-blocking UI items 5 (all fixed); builder resumes 1; backend tests 341 and mobile 609 at round 1 (round 2 counts not checked).

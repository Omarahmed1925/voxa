# Retro: Job 008-voxa-usage

**Date**: 2026-12-09 | **Result**: APPROVE expected (round 2 all PASS; decision.md not read, may be in progress) | **Rework rounds**: 1 (round 1 -> round 2) | **Trigger**: rework round

## Review summary
- Round 1: security CHANGES (3 quota bypasses). Code, database, performance, store PASS. UI and UX raised items, 2-3 reviewers each. Round 2: all PASS, database carried over.
- Bypasses: (1) disconnect after deltas refunded the unit, because spec AC5 said "disconnect counts 0". (2) Parallel sends with a duplicate clientMessageId cost many provider calls but counted once. (3) Non-streamed /assist was classified with both quotas exhausted.
- Fix: all three closed in round 2, plus the repeated UI items (login wait countdown, banner clearance, long-email wrap, Profile hierarchy). They were fixed in-job, not carried forward.

## What went wrong
1. **The spec encoded an abuse path.** The builder implemented AC5 as written and the reviewer flagged the result. No spec-time check asked "how does a client exploit this rule?".
2. **Login throttle churn at build time.** The automated commit security review flagged the in-memory throttle 5 times in a row: LRU eviction bypass, fail-closed global DoS, eviction of failure-holding entries, IP fail-closed DoS, IP fail-open bypass. Each fix opened the opposite hole. The orchestrator ended by moving per-email lockout to Postgres (atomic reservation, HMAC key) and keeping the per-IP limiter fail-open as defence in depth. The bounded-memory design was a trade-off between bypass and DoS and could not be closed.
3. **Builder interrupted twice by API rate limits** and resumed. The recovery cost is not recorded. Same class as 003 (usage limit) and 007 (rate limit).
4. Quota paths were tested per endpoint, not as a matrix of (stream/non-stream) x (quota state) x (disconnect/duplicate). The gaps were in the combinations.

## What went right
- Security reviewer found all three bypasses by tracing real paths. The commit-time security review caught the throttle holes before the round-1 review.
- Moving security state to Postgres ended the churn. Repeated UI findings were fixed in-job (as in 007).
- Round 2 was cheap, with database carried over.

## Patterns across jobs (2+ -> improve candidates)
1. **Spec rules that encode an abuse path** (008 AC5 refund on disconnect; 007 AC28 disconnect vs paid work, the opposite shape on the same disconnect event). Candidate: spec-writer agent plus knowledge/security.md. For any AC about metering, quotas, refunds, idempotency or disconnect, the spec must include an abuse line ("what if the client disconnects, replays, parallelises or retries?"). Default: charge on provider call start, not on delivery. Scope: paid or metered features.
2. **Bounded in-memory security state** (008 throttle, 5 iterations; 002 auth throttling not checked). Candidate: knowledge/security.md. Any limiter, lockout or dedupe state must be bounded and durable (DB or shared store), or the fail-open/fail-closed choice must be written down per layer. Never evict entries that hold failures. Test an eviction-pressure case. Scope: auth and quota code.
3. **Claimed by mock or unit test, fails on the real path** (004, 007, 008 parallel duplicate send). Candidate: swe-conventions.md. Concurrency ACs need a real parallel test.
4. **Rate-limit or environment interruptions of long builder runs** (003, 007, 008; 006 environment stall). Candidate: factory SKILL.md. Split large builds into checkpointed commits, have the builder write progress to build.md before each long step, and record the interruption and the resume point.
5. **Repeated non-blocking findings**: fixed in-job in 007 and 008, carried forward in 003, 004, 006. Candidate: make 2+ reviewers a fix-in-job rule in the decide step.

## Questions
- Should the commit security review stop after 2 identical-class findings and escalate the design, not patch it?
- Does the spec template need a mandatory "abuse cases" section for metered features?

## Metrics
Rework rounds 1; blocking findings 3 (all security, all fixed); commit-review flags 5 (throttle); builder resumes 2; UI items raised by 2-3 reviewers fixed in-job.

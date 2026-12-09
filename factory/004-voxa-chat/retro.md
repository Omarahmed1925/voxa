# Retro: Job 004-voxa-chat (Gemini chat, stage 4)

**Date**: 2026-12-09 (written late; skipped at merge on 2026-12-07, squash 55767f8) | **Result**: APPROVE | **Rework rounds**: 1 (round 1 -> round 2 -> approve; visual loop PASS 89 at iter 2)

## Review summary
- Round 1: code, database, performance, ux, ui, store-compliance PASS; **security CHANGES (1 MEDIUM, 2 LOW)**. Round 2: only security + code re-ran, both PASS; others carried over with diff evidence (be26608..HEAD touched README, ChatService, application.yml, 2 tests).
- Blocking cause: the "never log content/key" test was vacuous. `@MockBean AiProvider` meant the real RestClient never ran, and only `org.hibernate.SQL` was raised, so bind values were never printed. Spring 6.2 `DefaultRestClient` logs `Writing [<body>]` at DEBUG.
- Fix: `ChatLoggingIntegrationTest` with the real provider against a JDK HttpServer stub, `org=TRACE`, sentinels, presence asserts and negative controls. It found 2 further leaks the reviewer missed (`ResourceRegistryStandardImpl`, `EntityPrinter`). The Cf-char strip in auto-title was fixed too (LOW).

## What went right
- Security rewrote a vacuous test into a proven one, then re-ran it itself (0 sentinels). The 002 carry-forward (log capture + negative controls) was applied.
- Cheap round 2: carry-over reviewers cited the diff range. No mobile change, so no UI regression risk.
- Reviewers cited screenshots by filename, and the visual loop caught real defects (evidence/README.md).

## Patterns across jobs (2+ -> improve candidates)
1. **"Never log X" proven on the wrong path** (002 D1 pgjdbc DETAIL via Hibernate; 004 vacuous mocked-provider test; 001 body-logging risk). 3 jobs, 2 of them reworked. Mocks and happy paths hide hidden log sources.
   - Candidate: knowledge/security.md + database.md rule. Log-hygiene tests must use real driver, ORM and HTTP client, raise parent loggers to TRACE, plant sentinels, assert presence, record a negative control. List known sources: pgjdbc `logServerErrorDetail`, `orm.jdbc.bind/extract`, `EntityPrinter`, `web.client`, coyote http11. Scope: any job that handles content, PII or keys.
   - Candidate: spec template should name this test shape. In 002 and 004 the spec only asked for a mocked/unit test, which caused both reworks.
2. **Non-blocking findings repeated and carried forward** (003 FAB overlap by 3 reviewers; 006 timer lock by 3 reviewers; 004 Send button, hit areas, `addListener(setState)`, AppBar alignment). 3 jobs. Candidate (003 #1 again): promote a finding raised by 2+ reviewers or already carried once to blocking or fix-in-job. Target: reviewer agents and the decide step.
3. **Evidence gaps accepted as environment limits** (001, 003, 004): CI not run at decision (branch unpushed; here "confirm CI green" became a merge condition), `find.bySemanticsLabel('Loading messages')` unmatched and left open, text200 shots affected by the Gboard banner. Candidate: an unverified item in build.md must be an owner-visible open item or a CHANGES, not carry-forward text.
4. **Reviewer coverage and carry-over** (003 UX opened 4 shots, 006 code reviewer did not re-run tests). In 004 the code reviewer did not re-run in either round, while security did. Candidate: reviewers state what they did not run or open. Target: code/ux agents.
5. **Missing or unapplied motion/token rule**: `Curves.easeOutCubic` literal (004) alongside the 002/003 "left off the design system" carry-forwards. Candidate: lint or grep gate for `Curves.`/`Duration(` in presentation. Target: ui-system.md checklist.

## Other observations
- Release blockers R1-R5 (AI report, Gemini consent, privacy/Data Safety, content rating, moderation) were all deferred. R4 was not in README until the reviewer added it. Question: should store-compliance carry a standing "pending before release" list file instead of README?
- No idempotency key; a retry after a lost response duplicates the turn. Decision says to address it before stage 5+. Stage 5 and 6 retros do not mention it, so check it is tracked.
- Process: the retro was skipped although the rule says to write one after a rework round. Question: should the orchestrator block "merged" in board.json until retro.md or a retro-log line exists?

## Metrics
Rework rounds 1; blocking findings 1 MEDIUM + 2 LOW (all fixed); non-blocking carry-forward about 20; visual iterations 2; backend tests 227 -> 230; mobile 398.

# Research: Retro evidence for two lessons (cycle 2026-12-06-output-files-log-capture)

Sources mined: factory/001-voxa-scaffold/{retro,decision,build}.md + round-1/*, factory/002-voxa-auth/{retro,decision,build,spec}.md + round-1/*, round-2/*, factory/retro-log.md (2 entries, both full retros). Read 2026-12-06.

## Lesson (a): an agent's deliverable is a file at the exact given path, and the orchestrator checks that it exists before moving on
**Distinct jobs: 2 (001, 002).** Two different mechanisms with one symptom: the output was not saved where the pipeline expected it (002 retro.md:188).
- 001, spec-writer had no Write tool: "The spec-writer agent lacked the Write tool, so it could not write `spec.md` itself" (001 retro.md:63). Root cause: "agent tool grants don't match the agent's output contract, and nothing checks this" (:64). Fixed in commit 6606f3c ("spec-writer keeps Write").
- 001, an input the pipeline needed was missing: "request.md pointed to `docs/voxa-spec.md`, which did not exist" (001 retro.md:59). Also "The repo was not a git repository" (:61). Root cause: "no check that the documents a request references actually exist before the job starts" (:60). Counted as 5 pre-job interventions (:228-233).
- 001, an installed skill file the pipeline relied on was a truncated stub (001 retro.md:69-70).
- 002, the round-1 UI and UX reviewers returned their reviews as text and wrote no file: "Round-1 UX and UI reviewers did not write their output files" (002 retro.md:108). Cause: a conflicting instruction, not a missing tool. The generic subagent note "Do NOT Write report/summary/findings/analysis .md files" overrode "Write only to your assigned output file" (:109-110). The orchestrator recovered by hand: `round-1/review-ui.md:3` and `round-1/review-ux.md:3` say "Recorded by the orchestrator: the reviewer returned this review as text instead of writing the file."
- 002, the fix worked: "Round-2 prompts said 'you MUST create this file with the Write tool', and every reviewer complied" (002 retro.md:112). This was listed as an orchestrator intervention (:357).
- 002 retro candidate B1 (:230-233) proposes the wording for every reviewer, plus retro-curator, approver and spec-writer, and an orchestrator existence check.

**What the factory does today (grep on 2026-12-06):**
- Has "MUST create … with the Write tool":
  - `.claude/agents/reviewer-ui.md:20` and `reviewer-ux.md:19` only.
  - The factory and flutter-factory skills, in the reviewer spawn step only: `skills/factory/SKILL.md:114`, `skills/flutter-factory/SKILL.md:126`.
- Has an existence check: review files only (`factory/SKILL.md:31,126`; `flutter-factory/SKILL.md:34,139`). Missing review files are recorded verbatim with a provenance note.
- All 15 agents now have Write in `tools:`, so the tool-grant gap is closed.
- **Remaining gaps:**
  - No "MUST create" line in reviewer-code, -security, -database, -performance or -store-compliance, or in spec-writer, builder, approver, retro-curator, curator, evaluator, skill-editor or researcher. Their only line is "Write only to …" (e.g. approver.md:75, retro-curator.md:163, curator.md:142, evaluator.md:221).
  - No existence check after the spec-writer (spec.md), builder (build.md), approver (decision.md) or retro-curator (retro.md).
  - `skills/improve/SKILL.md` has no "MUST create" and no existence check for research/*.md, proposal.md, diff.md or eval.md. `:109` says only "Researchers write only their own research/<topic>.md". This cycle's prompts add the wording by hand.
  - No job-start precondition check: grep for precondition, git repo or referenced docs finds nothing in any factory skill.

**General phrasing:**
- Every file-producing agent states near the top that its deliverable is the file at `output_file`, created with the Write tool. That file is a required pipeline artifact, and a generic "no report files" instruction does not apply to it. Returning the content only as a message is a failure.
- After each agent returns, the orchestrator checks that the expected file exists and is not empty before the next stage. If it is missing, the orchestrator re-prompts the agent or records the returned text verbatim with a provenance note.
- Before a job starts, the orchestrator checks that every input the job references exists: documents, the repo, skill files and tool grants.

## Lesson (b): any "never in logs" requirement gets a real-stack test that captures the logs
**Distinct jobs: 2 (001, 002).** "each job found a different *hidden* log source" (002 retro.md:189).
- **001, mobile debug HTTP logging.** Found by review (security), not by a test. Quotes:
  - "`dio_factory.dart:28-29` logs request and response bodies with `requestBody: true` and `responseBody: true` … debug logs will contain passwords and access/refresh tokens" (001 round-1/review-security.md:54).
  - The approver made it stage-2 acceptance item 1 (001 decision.md:46; retro.md:38).
  - Tests missed it because no auth endpoints existed yet. It was a forward risk, not a live leak (retro.md:154-155).
- **001 → 002, how it was prevented.** Carry-forward 4.1 set all dio logger flags to false. `mobile/test/data/api/dio_logging_test.dart:14`:
  - captures `logPrint` across login, a silent refresh and `/me`;
  - asserts "logging is on" (`*** Request ***`, :66), so the absence checks are not vacuous;
  - asserts no password, tokens, `Bearer` or body keys appear (:67-79);
  - also asserts the flag values (:110-118).
  - Evidence: 002 build.md:440-443.
- **002, D1: the email reached the application ERROR log on the unique-violation race.** Found by review (database, blocking). Quote: "pgjdbc's default `logServerErrorDetail=true` puts the server DETAIL into the exception message … Hibernate's `SqlExceptionHelper` logs that message at ERROR" (002 round-1/review-database.md:13).
  - Security found the same mechanism on another path and rated it LOW, "cannot happen today" (round-1/review-security.md:91). The difference was reachability analysis (retro.md:99-104).
  - **Why the tests missed it:**
    - The spec's test table asked only for a **mocked** `DataIntegrityViolationException` (spec.md:373; retro.md:85).
    - `SchemaMigrationIntegrationTest` went through `JdbcTemplate`, not the ORM, "and captured no log output" (retro.md:88).
    - The log-hygiene greps (build.md:380-395) "used the happy-path flows. They never triggered the race" (retro.md:89).
    - Root cause, from retro.md:90: "No step drove the *error paths* through the real driver and ORM with log capture."
  - **What caught it and now prevents it:** `DuplicateEmailIntegrationTest` (build.md:524, 536-548).
    - It runs on real Postgres with `OutputCaptureExtension`.
    - It asserts the violation *was* logged (`23505` plus the constraint name), then asserts the email, `Key (`, `Failing row contains` and the hash are absent.
    - It covers a second vector (a CHECK violation).
    - Negative control: both tests fail with the setting forced back to true (build.md:549-551).
    - Separately, a 12-way race on compose produced 0 email hits (retro.md:64).
- **Still open (002):** the Postgres *server* log still prints DETAIL (round-1/review-database.md:40; decision.md:48). No test covers it.
- **Flutter-side gap:**
  - Only the dio `logPrint` sink is captured, and only against a stubbed adapter, on success and refresh paths.
  - Nothing automated captures `print`/`debugPrint`, `FlutterError` or uncaught-error output app-wide. A grep of `mobile/test` and `lib` finds no `runZoned`, `ZoneSpecification` or `debugPrint =` override.
  - Error paths are not exercised with capture: invalid credentials, a conflict on register, refresh rejected.
  - No negative control is recorded for the dio test.
  - Device logcat checks were manual greps (build.md:395-396, 607). One of them surfaced an unexplained log line, `Error: ServerException(statusCode: 401, … INVALID_CREDENTIALS …)`, from a sink no test captures.
- Existing rules say *what* never to log (security.md:66, database.md:152) but not how to verify it. No agent or skill mentions log capture or negative controls (grep on 2026-12-06).

**General phrasing:** every "X never appears in logs" requirement needs a test that:
- runs the real stack (real driver, ORM and framework, or the real client logger);
- drives each **error path** named in the spec, not only the happy path;
- captures all log output;
- asserts that the event was logged (non-vacuous) and that the sensitive values are absent;
- is shown to fail with the fix reverted.

Library layers (DB driver error detail, ORM exception logging, catch-all handlers, debug HTTP loggers, the DB server log) are log sources too. The spec's test table should name this test, because a mocked exception cannot show what a library logs. On mobile, capture the app-wide print and debug output in tests, not only the HTTP logger.

## Recurrence summary
| Lesson | Jobs | Found by | Gap remaining |
|---|---|---|---|
| (a) output file at exact path plus existence check | 001, 002 | orchestrator | other agents, non-review stages, the improve loop, pre-job checks |
| (b) never-in-logs gets a real-stack log-capture test | 001, 002 | review (security, database), not tests | spec-writer/builder rules, app-wide Flutter capture, DB server log |

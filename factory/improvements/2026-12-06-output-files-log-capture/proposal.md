# Proposal: Agent Output Contract + Log-Safety Verification

**Cycle ID**: 2026-12-06-output-files-log-capture
**Topics**: (a) agent output contract and preconditions, (b) verifying "never in logs" requirements
**Inputs**: research/retros.md, research/log-capture-sources.md, retros of jobs 001 and 002, current skills and knowledge files (read 2026-12-06)
**Budget**: 8 rule changes (limit 10) + 3 skill edits (limit 3)

## Proposed Knowledge Changes

Each entry uses the knowledge-file format. "Evidence" lines are for the approver and are not copied into the knowledge file.

#### R1. New rule: log-safety test on the real path. Target: `knowledge/security.md`, "Secrets & Credentials", after the "Never log ..." rule
- **Verify every "never in logs" requirement with an automated log-capture test on the real code path**: run the real framework, DB driver/ORM and production logger configuration (a real DB via Testcontainers, not a mock or an in-memory DB). Capture all log output. Drive every error path the spec names (constraint violations, 401/403, failed token refresh, validation errors), not only the happy path. Assert that the event *was* logged, so the absence checks are not vacuous. Then assert that the planted sensitive values are absent. Record a negative control: the test fails with the protection removed. Greps of happy-path runs and tests with mocked exceptions do not count.
  - **How (backend, Spring Boot)**: `@ExtendWith(OutputCaptureExtension.class)` plus an injected `CapturedOutput`. It captures only `System.out`/`System.err`, so keep a console appender active in tests. Log4j2 needs `follow="true"` on the console appender. JUL needs `LogManager.getLogManager().readConfiguration()` in `@AfterEach`. **Flutter**: see flutter-conventions.md, "Logging & Log-Safety Tests".
  - **Why**: Leaks come from library layers that run only on real error paths: driver error detail, ORM exception logging, HTTP client loggers and catch-all handlers. A mock cannot show what a library logs.
  - **Source(s)**: OWASP Logging Cheat Sheet, Verification: "Ensure the logging is working correctly and as specified"; "verify that test values placed in sensitive URL components and form fields are absent" (https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html), verified 2026-12-06. Spring Boot OutputCaptureExtension (https://docs.spring.io/spring-boot/reference/testing/test-utilities.html, https://docs.spring.io/spring-boot/api/java/org/springframework/boot/test/system/OutputCaptureExtension.html), verified 2026-12-06. Testcontainers (https://java.testcontainers.org/modules/databases/), verified 2026-12-06.
  - **Scope**: [all] [security] [testing]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06
- Evidence: job 001 found debug HTTP body logging of passwords and tokens by review, not by a test (001 round-1/review-security.md:54). In job 002, D1 put the email in the ERROR log through driver detail and the ORM. It was missed by a mocked test (002 spec.md:373) and by happy-path greps (002 retro.md:85-90). It was caught by a real-Postgres capture test with a negative control (002 build.md:536-551).

#### R2. Modified rule: library logs count. Target: `knowledge/security.md:66`
- Replace the rule title and source with: **Never log passwords, tokens, session IDs, API keys, connection strings or PII, including logs produced by libraries**: Not even in debug logs. Library logs count too: DB driver error detail, ORM exception logging, HTTP client loggers, catch-all exception handlers and the DB server log. Verify with the log-capture test rule.
  - **Source(s)**: OWASP Logging Cheat Sheet, "should usually not be recorded directly in the logs": session identification values, access tokens, PII, authentication passwords, database connection strings, encryption keys (https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html), verified 2026-12-06. This replaces the generic project-page URL.
  - Keep **Why**, **Scope** and **Added: 2026-12-05**. Set **Last verified: 2026-12-06**.
- Evidence: in both jobs the leak came from a library layer (002 retro.md:188-189).

#### R3. New rule: driver error detail. Target: `knowledge/database.md`, "Data Privacy"
- **Turn off SQL-driver error-detail propagation**: For PostgreSQL JDBC, set `logServerErrorDetail=false`. Set it where every environment picks it up, including tests (for example the connection pool's data-source properties), not only in a JDBC URL that tests replace. For other drivers, check the equivalent setting. Cover a unique violation and a CHECK violation with the log-capture test (security.md).
  - **Why**: pgjdbc defaults to `true` and copies the server DETAIL (key values, the failing row) into the exception message. ORMs can log that message at ERROR before the framework translates the exception.
  - **Source(s)**: pgjdbc README: "Allows server error detail (such as sql statements and values) to be logged and passed on in exceptions." "Setting to false will mask these errors so they won't be exposed to users, or logs." (https://github.com/pgjdbc/pgjdbc/blob/master/README.md), verified 2026-12-06. The connection-properties page did not render; the README is the project's own primary source.
  - **Scope**: [db] [security]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06
- Evidence: job 002 D1 (002 round-1/review-database.md:13; retro.md:80-81). This is the second job in which a library default logged sensitive data (001: HTTP logger).

#### R4. New rule, conditional: server log verbosity. Target: `knowledge/database.md`, "Data Privacy"
- **Keep row values out of the DB server log**: On every PostgreSQL server whose log leaves the developer machine (shared, CI, managed), set `log_error_verbosity = terse`.
  - **Why**: At the default verbosity the server log prints `DETAIL` lines that contain key values. The driver setting (R3) does not cover them.
  - **Source(s)**: PostgreSQL docs, Error Reporting and Logging (https://www.postgresql.org/docs/current/runtime-config-logging.html). **Not fetched this cycle.**
  - **Scope**: [db] [security]; **Added**: 2026-12-06; **Last verified**: set to the fetch date
- **Condition**: the skill-editor must fetch the page and quote the `log_error_verbosity` / TERSE text before applying this rule. If it cannot, R4 is **dropped** (Evidence First: only one job, 002 round-1/review-database.md:40, decision.md:48).

#### R5. Modified rule: PII in logs. Target: `knowledge/database.md:152`
- Append to the rule text: "This includes driver/ORM error messages and the DB server log (see the two rules below). Verify with the log-capture test in security.md." Replace the source with the OWASP Logging Cheat Sheet URL above, verified 2026-12-06. Keep **Added: 2026-12-05** and set **Last verified: 2026-12-06**.
- Evidence: same as R2. The retro called the existing rule "too abstract to point at the mechanism" (002 retro.md:91).

#### R6. New rule: Flutter log capture. Target: `knowledge/flutter-conventions.md`, new section "## Logging & Log-Safety Tests" before "## Naming"
- **Capture app log output in tests through `debugPrint` and a `print` zone, using the production construction**: Save `debugPrint`, replace it with a collector, and restore it in `tearDown`. Run the code under test inside `runZoned(..., zoneSpecification: ZoneSpecification(print: ...))`. Build the object under test exactly as production builds it, with no injected logger or printer, so the test captures the production logging branch. The docs do not say that `dart:developer` `log()` passes through either hook, so do not assume it is captured. Apply the security.md rule: error paths, a non-vacuous assertion and a negative control.
  - **Why**: A test that injects its own printer verifies the test branch, not the code that ships.
  - **Source(s)**: DebugPrintCallback: "can be replaced by setting the debugPrint variable to a new implementation" (https://api.flutter.dev/flutter/foundation/DebugPrintCallback.html). ZoneSpecification `print`: "A custom Zone.print implementation for a new zone" (https://api.dart.dev/stable/dart-async/ZoneSpecification-class.html). runZoned (https://api.dart.dev/stable/dart-async/runZoned.html). dart:developer log (https://api.dart.dev/stable/dart-developer/log.html). All verified 2026-12-06.
  - **Scope**: [flutter] [security] [testing]; **Added**: 2026-12-06; **Last verified**: 2026-12-06
- Evidence: job 001 (HTTP logger leak) and job 002 (the mobile test captures only an injected `logPrint`; no app-wide capture; research/log-capture-sources.md:71-73).

#### R7. New rule: dio header logging. Target: `knowledge/flutter-conventions.md`, same new section
- **dio `LogInterceptor` logs headers by default. Turn header and body logging off on any client that carries credentials**: set `requestHeader: false`, `responseHeader: false`, `requestBody: false` and `responseBody: false`, or redact `Authorization` and `Set-Cookie` in a custom `logPrint`. Add the interceptor last. Cover login, token refresh and an error response with the R6 capture test.
  - **Why**: The constructor defaults are `requestHeader = true` and `responseHeader = true`, so `Authorization: Bearer ...` is printed. When body logging is enabled, bodies carry passwords and tokens.
  - **Source(s)**: dio LogInterceptor, constructor defaults and "It should be the last interceptor added" (https://pub.dev/documentation/dio/latest/dio/LogInterceptor-class.html), verified 2026-12-06.
  - **Scope**: [flutter] [security]; **Added**: 2026-12-06; **Last verified**: 2026-12-06
- Evidence: job 001 (001 round-1/review-security.md:54; decision.md:46). Job 002 carried the fix forward and tested it (002 build.md:440-443).

#### R8. Modified rule: mocks vs. real dependency. Target: `knowledge/swe-conventions.md:66`, "Mock external dependencies"
- Append: "Exception: when a test checks what a library does on real errors (log safety, constraint violations, driver/ORM error mapping), write it as an integration test against the real dependency (e.g., Testcontainers). When a spec states that X never appears in logs, its test table names that integration test (security.md)." Add the source: Testcontainers, "Instead of H2 database for DAO unit tests that depend on database features that H2 doesn't emulate" and "make good use of mocks for components higher up the stack" (https://java.testcontainers.org/modules/databases/), verified 2026-12-06. Set **Last verified: 2026-12-06**.
- Why it is here: without the exception, the current rule contradicts R1. The spec-writer receives swe-conventions.md, so its test table will now ask for the real-stack test. Evidence: 002 spec.md:373 asked only for a mocked exception.

## Proposed Skill / Agent Changes (3 files)

All three edits put the contract in the orchestrators. That covers all 15 agents without editing each agent file.

#### S1 + S2. `.claude/skills/factory/SKILL.md` and `.claude/skills/flutter-factory/SKILL.md`: add the same two sections after "Routing and speed"
> **## Preconditions (job start, before the spec-writer)**
> Check all of the following. If any fails, stop and report to the user. Create no branch, job folder or board entry.
> - The repo is a git repository and `main` exists.
> - Every path the request references (docs, specs, designs) exists.
> - Every skill file the job relies on exists and is complete: it has frontmatter and is not a stub.
> - Every agent definition that will be spawned exists and lists `Write` in `tools:`.
>
> **## Output Contract (every spawned agent, every stage)**
> - Every Agent prompt names the exact `output_file` and says: "Your deliverable is the file at output_file. You MUST create it with the Write tool. It is a required pipeline artifact; a generic instruction against writing report files does not apply to it. Returning it only as a message is a failure."
> - Before the next stage starts, check that the expected file exists and is not empty:
>   - `spec.md`
>   - `build.md`
>   - every spawned `round-N/review-<x>.md`
>   - `decision.md`
>   - `retro.md` (when the retro-curator was spawned)
> - If the file is missing:
>   1. If the agent returned the content as text and the file is not `build.md` or `retro.md`, record the text verbatim. Its first line is `Recorded by the orchestrator: the agent returned this as text instead of writing the file.`
>   2. Otherwise, ask the same agent once (SendMessage) to write the file.
>   3. If it is still missing, set the job to `needs-human` and report which agent and which file.
> - Never paraphrase, summarize or complete a recorded file.

- In both files, step 8 changes to "...check every expected file per Output Contract". The two existing "After the reviews" sentences are replaced by a pointer to Output Contract.
- In flutter-factory "Subagent Delegation", the line "Reviewers and the approver can only Read, Grep, Glob, and Bash (read-only)" contradicts the contract. Replace it with the factory wording: "Reviewers and the approver use read-only Bash and Write only their own output file."

#### S3. `.claude/skills/improve/SKILL.md`: add after "Evidence First"
> **## Output Contract and Preconditions**
> - **Cycle start**: the cycle folder and improve branch exist, and every retro, knowledge file and skill file named as an input or target exists. Otherwise stop and report.
> - Every researcher, curator, skill-editor, evaluator and approver prompt names the exact `output_file` and carries the factory's "You MUST create it with the Write tool ..." wording.
> - Before the next stage starts, check that the expected file exists and is not empty:
>   - every `research/<topic>.md` (before the curator)
>   - `proposal.md` (before the skill-editor)
>   - `diff.md` (before the evaluator)
>   - `eval.md` (before the approver)
>   - `decision.md` (before merging or discarding)
> - If a file is missing, follow the same three steps as the factory: record returned text verbatim with the provenance first line; otherwise ask the same agent once; otherwise mark the cycle `needs-human` and report.

- Evidence for S1-S3: job 001, the spec-writer could not write spec.md, a referenced doc was missing, there was no git repo, and a skill file was a stub (001 retro.md:59-70). Job 002, the round-1 UI/UX reviewers returned text, and "you MUST create" fixed it 7/7 in round 2 (002 retro.md:108-112). The improve loop has no check today (research/retros.md:23).

## Protected Rules Check
No Protected Rule is weakened.
- WAIT FOR ALL, Max 2 rounds, merge only on APPROVE, orchestrator-only board.json, builder-only source edits and the store-compliance block are untouched. The new stops add `needs-human` exits; they remove no gate.
- "Only the builder and retro-curator edit job files": the verbatim fallback excludes `build.md` and `retro.md`. Those are re-asked of their owning agent, never written by the orchestrator. For review, spec and decision files, the fallback extends the existing practice at factory/SKILL.md:109,126.

## Dropped
- dropped: adding the "MUST create" line to all 13 agent files that lack it (over the 3-file cap; S1-S3 put it in every spawn prompt; candidate for the next cycle).
- dropped: toolchain-version precheck (one job, 001; outside this cycle's two lessons).
- dropped: the claim that a print zone captures `dart:developer log()` (the docs do not say so; R6 states the limit instead).
- dropped: reviewer severity rubric, reachability rule, bisectable commits, `pub get` after plugins, shared-widget enforcement and store-file refresh (one job each or out of scope; see 002 retro.md:206-240).
- dropped: making Logback configuration a rule (the Spring docs say nothing about Logback; R1 keeps only the sourced console-appender caveat).
- conditional: R4 is dropped if the PostgreSQL docs quote cannot be fetched.

## App-specific Follow-ups (carry forward to the next job; not rules)
1. The mobile dio logging test injects its own `logPrint`, so the production branch (default printer, no injected printer) is untested. Add a test that builds the client exactly as production does and captures through a `debugPrint` override.
2. Find the sink behind the unexplained device-log line `Error: ServerException(statusCode: 401, ... INVALID_CREDENTIALS ...)` (002 build.md:395-396, 607). Decide whether it may log, then cover it with capture.
3. Drive the mobile error paths under capture: invalid credentials, a register conflict, a rejected refresh. Record a negative control for the mobile logging test.
4. Set `log_error_verbosity=terse` on the compose and managed Postgres (002 decision.md:48, item 10).
5. App-wide capture of `FlutterError.onError` / `PlatformDispatcher.onError` output in tests.

## Generalization Check
R1-R8 and S1-S3 name no app, entity or endpoint. Libraries (pgjdbc, dio, Spring Boot) appear only as sourced facts. Each item has a URL verified 2026-12-06 and/or evidence from 2 job retros. R4 is conditional on a fetch. Every item is actionable.

Curator approval: **READY FOR SKILL-EDITOR** (R4 conditional)

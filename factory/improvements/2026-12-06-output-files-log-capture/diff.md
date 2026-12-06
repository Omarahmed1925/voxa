# Diff: Agent Output Contract + Log-Safety Verification

**Cycle**: 2026-12-06-output-files-log-capture
**Branch**: `improve/2026-12-06-output-files-log-capture` (uncommitted; the orchestrator commits)
**Files edited (7)**: knowledge/security.md, knowledge/database.md, knowledge/flutter-conventions.md, knowledge/swe-conventions.md, .claude/skills/factory/SKILL.md, .claude/skills/flutter-factory/SKILL.md, .claude/skills/improve/SKILL.md

## R4 fetch check (condition met, R4 applied)

Fetched https://www.postgresql.org/docs/current/runtime-config-logging.html on 2026-12-06 (page title "19.8. Error Reporting and Logging", PostgreSQL 19). The `log_error_verbosity (enum)` entry says, verbatim:
> "Valid values are TERSE, DEFAULT, and VERBOSE, each adding more fields to displayed messages. TERSE excludes the logging of DETAIL, HINT, QUERY, and CONTEXT error information."

## Knowledge changes

### R1: knowledge/security.md, "Secrets & Credentials" (added after the "Never log ..." rule)
- Added: **Verify every "never in logs" requirement with an automated log-capture test on the real code path**, with How (Spring Boot OutputCaptureExtension/CapturedOutput, console appender, Log4j2 `follow="true"`, JUL `readConfiguration()`, Flutter pointer), Why, Sources (OWASP Logging CS, Spring Boot x2, Testcontainers), Scope [all] [security] [testing], Added/Last verified 2026-12-06.
- Deviation: none (text copied from the proposal).

### R2: knowledge/security.md:66 (modified)
- Before: `**Never log passwords, tokens, API keys, or database credentials**: Not even in debug logs.` Source `https://owasp.org/www-project-logging-cheat-sheet/`, verified 2026-12-05.
- After: `**Never log passwords, tokens, session IDs, API keys, connection strings or PII, including logs produced by libraries**: Not even in debug logs. Library logs count too: DB driver error detail, ORM exception logging, HTTP client loggers, catch-all exception handlers and the DB server log. Verify with the log-capture test rule below.` Source: OWASP Logging Cheat Sheet quote + cheatsheetseries URL, verified 2026-12-06. Why/Scope/Added 2026-12-05 kept; Last verified 2026-12-06.
- Deviation: "the log-capture test rule" became "the log-capture test rule below" because R1 sits directly beneath it.

### R5: knowledge/database.md:152, "Never log PII or sensitive data" (modified)
- Appended: "This includes driver/ORM error messages and the DB server log (see the two rules below). Verify with the log-capture test in security.md."
- Source `Sensitive Data Logging (https://owasp.org/)` changed to `OWASP Logging Cheat Sheet (https://cheatsheetseries.owasp.org/cheatsheets/Logging_Cheat_Sheet.html), verified 2026-12-06`. Added 2026-12-05 kept; Last verified 2026-12-06.
- Deviation: none.

### R3: knowledge/database.md, "Data Privacy" (added after R5's rule)
- Added: **Turn off SQL-driver error-detail propagation** (`logServerErrorDetail=false`, set where tests pick it up too, e.g. pool data-source properties; cover unique and CHECK violations with the capture test). Source: pgjdbc README quotes, verified 2026-12-06. Scope [db] [security].
- Deviation: the curator's note "The connection-properties page did not render ..." was left out of the knowledge file. It explains the research and is not part of the rule.

### R4: knowledge/database.md, "Data Privacy" (added after R3)
- Added: **Keep row values out of the DB server log**: set `log_error_verbosity = terse` on every PostgreSQL server whose log leaves the developer machine (shared, CI, managed).
- Source: the PostgreSQL docs quote above, verified 2026-12-06. Scope [db] [security]; Added/Last verified 2026-12-06.
- Deviation: in the Why line, "(R3)" became "the driver setting above", because knowledge files don't use cycle IDs.

### R6 + R7: knowledge/flutter-conventions.md, new section "## Logging & Log-Safety Tests" (before "## Naming")
- R6 added: **Capture app log output in tests through `debugPrint` and a `print` zone, using the production construction**. It notes that capture of `dart:developer log()` is not documented. Sources: DebugPrintCallback, ZoneSpecification, runZoned, dart:developer log, verified 2026-12-06. Scope [flutter] [security] [testing].
- R7 added: **dio `LogInterceptor` logs headers by default. Turn header and body logging off on any client that carries credentials** (four flags false, or redact `Authorization`/`Set-Cookie`; add it last). Source: dio LogInterceptor API page, verified 2026-12-06. Scope [flutter] [security].
- Deviations: "the R6 capture test" became "the capture test above". The proposal's one-line Scope/Added/Last verified was split into the file's usual three bullet lines.

### R8: knowledge/swe-conventions.md:66, "Mock external dependencies" (modified)
- Before: `Don't call real APIs, databases, or file systems in unit tests. Inject mocks.`
- After: adds "Exception: when a test checks what a library does on real errors (log safety, constraint violations, driver/ORM error mapping), write it as an integration test against the real dependency (e.g., Testcontainers). When a spec states that X never appears in logs, its test table names that integration test (security.md)."
- Source: the Testcontainers quotes were appended to the existing source, verified 2026-12-06. Last verified 2026-12-06.
- Deviation: none.

## Skill changes

### S1: .claude/skills/factory/SKILL.md
- Step 8. Before: `check every expected review file exists`. After: `check every expected file per "Output Contract"`.
- Spawning bullet. Before: `Tell each agent: "you MUST create your output_file with the Write tool".` After: `Give each agent its output_file and the "MUST create" wording from "Output Contract".`
- "After the reviews". Before: two sentences (check that every expected review file exists; record a returned message verbatim). After: `Check every expected review file per "Output Contract".`
- Added: the sections "## Preconditions (job start, before the spec-writer)" and "## Output Contract (every spawned agent, every stage)", placed after "Routing and speed" (after "Release tag") and before "## Rules". The text matches the proposal.
- Deviation: the expected-file list was folded into one line instead of five sub-bullets (asked to keep edits concise). The content is unchanged.

### S2: .claude/skills/flutter-factory/SKILL.md
- The same four edits as S1. The two new sections sit after "Routing and speed" and before "## Store Compliance".
- Subagent Delegation. Before: `Reviewers and the approver can only Read, Grep, Glob, and Bash (read-only).` After: `Reviewers and the approver use read-only Bash and Write only their own output file.` (factory wording).
- Deviation: the same list folding as S1.

### S3: .claude/skills/improve/SKILL.md
- Added: the section "## Output Contract and Preconditions" after "Evidence First" and before "Evaluation Gate". It has four bullets: cycle-start check; the output_file + "MUST create" wording in every agent prompt; the expected-file checks (research/*, proposal, diff, eval, decision), each with its stage; and the three-step missing-file fallback.
- Deviation: added a pointer to where the full wording lives: `(.claude/skills/factory/SKILL.md, Output Contract)`. The expected-file list was folded into one line.

## Not changed
- knowledge/CHANGELOG.md was not touched. Per improve/SKILL.md, the approver adds the entry on ADOPT, and the brief limited edits to 7 files.
- No agent files changed. The proposal moved this to a later cycle.
- factory/board.json was not touched. It already had uncommitted changes from the orchestrator.

## Protected rules
None of these were weakened: WAIT FOR ALL, max 2 rounds, merge only on APPROVE, orchestrator-only board.json, builder-only source edits, and the store-compliance block. The new steps only add `needs-human` exits. The verbatim fallback excludes `build.md` and `retro.md`, so the "only the builder and retro-curator edit job files" rule still holds.

## Totals
- Rules added: 5 (R1, R3, R4, R6, R7)
- Rules modified: 3 (R2, R5, R8)
- Skills changed: 3 (S1, S2, S3)
- Agents changed: 0

## Ready for Evaluator
The edits are in the working tree on `improve/2026-12-06-output-files-log-capture`. They are not committed yet; the orchestrator commits them.

## Fixes after eval
- **B1**, files `.claude/skills/factory/SKILL.md` and `.claude/skills/flutter-factory/SKILL.md`, fallback step 1: "Keep the agent's own first line (`VERDICT: …` / `DECISION: …`) as line 1 and put `Recorded by the orchestrator: …` on the next line."
- **B1**, file `.claude/skills/improve/SKILL.md`, fallback bullet: "keeping the agent's own first line (`EVAL: …` / `DECISION: …`) as line 1 and the `Recorded by the orchestrator: …` note on the next line".
- **N2**, both factory skills, new step 0 in the new-job step list: "0. Check Preconditions (see Preconditions); stop if any fails".
- **N3**, file `.claude/skills/improve/SKILL.md`, Cycle start: "the orchestrator creates the cycle folder `factory/improvements/<date>-<slug>/` and the branch `improve/<date>-<slug>` before spawning researchers, then checks that both exist".

# Retro: Job 002-voxa-auth (Voxa stage 2: Authentication)

**Date**: 2026-12-06
**Result**: APPROVED (fast-forward merged to main at `feeb0b4`)
**Rework rounds**: 1 (round 1: 5 PASS / 2 CHANGES → round 2: 7/7 PASS → approved). Round 2 was the last allowed round.

## What Was Attempted

Build-order step 2 of Voxa: authentication end to end.
- **Backend**:
  - Flyway V2 (`users`, `refresh_tokens`, case-insensitive unique email, FK index)
  - a stateless JWT `SecurityFilterChain`
  - register / login / refresh / logout / `GET /me`
  - BCrypt(12)
  - access token 15 min, refresh token 30 days, stored hashed and rotated on every use, with reuse detection that revokes all of the user's tokens
  - the spec error codes
  - a JWT secret that fails fast in prod
  - Swagger bearer scheme
- **Mobile**:
  - Login and Register with mirrored validation
  - tokens in `flutter_secure_storage`
  - a dio interceptor with single-flight refresh
  - splash session restore
  - a Home placeholder
  - a go_router auth guard
- **Docs**: OpenAPI, README.
- **Carry-forward**: the four job-001 carry-forward items (debug body logging, validated `JWT_SECRET`, `SplashViewModel.retry()` error handling, a real-Postgres migration test) plus guidance items 5-6.

Acceptance criteria (request.md):
1. Register → login → /me → refresh → logout works through Swagger and the app.
2. An expired access token is refreshed silently. A reused refresh token is rejected and kills the session.
3. Required tests: service rotation/reuse, `@WebMvcTest` per endpoint, one Testcontainers flow, interceptor single-flight, form widget tests.
4. All four job-001 carry-forward items done and ticked in build.md.
5. `./mvnw test`, `flutter analyze`, `flutter test` pass locally and in GitHub CI.
6. Store: account deletion recorded as pending, not CHANGES. No passwords or tokens logged anywhere.

## Review Summary

### Round 1 (HEAD `076d911`)

| Reviewer | Verdict | Blocking | Non-blocking (most important) |
|---|---|---|---|
| Code | PASS | None | `7f2cbe4` does not compile alone. 6 🟢 notes: redundant `AsyncValue.guard`, `_endSession` double emit, broad `on Object` in `_refresh`, `change-me` substring check, stale `TOKEN_INVALID` ending a new session, user row vanishing after rotate. |
| Security | PASS | None | **LOW-1**: verification does not pin HS256. **LOW-2**: a DB constraint error could log PII through pgjdbc `logServerErrorDetail=true`, judged "cannot happen today". INFO-3 to INFO-6: register enumeration, Android auto-backup, logout-revoked token triggers reuse, pre-deployment items. |
| Database | **CHANGES** | **D1 (MEDIUM)**: the concurrent-register unique-violation path writes the email to the ERROR log (pgjdbc DETAIL via Hibernate `SqlExceptionHelper`). No real-Postgres test covers it. | Obs 1-6: revoke-all race, register runs as two transactions, Postgres server-side DETAIL logging, purge job + index, image pinning, backups. |
| Performance | PASS | None | BCrypt measures about 0.5 s against the "about 0.25 s" comments. Secure-storage read on every request (stage 3+). `refresh_tokens` growth. APK size baseline. |
| UI | **CHANGES** (but every finding labelled 🟡 / non-blocking) | None labelled blocking | U1: no shared text field; Email/Name config duplicated. U2: no `inputDecorationTheme`. U3: title hierarchy differs between Login and Register. U4: duplicated `'Voxa'` constant and scaffold frame. U5: Home placeholder uses a primary button for Log out and can render "Hi, ". |
| UX | PASS | None | 8 minor notes. Items 1-3 "worth doing": fields disabled while loading, developer-oriented "backend" wording, no up-front password hint. Others: autofill `username`, banner persists while editing, `go` vs `push`, "Hi, " flash. |
| Store-compliance | PASS | None | O1: iOS deployment target 13.0 vs the Flutter 3.50.2 minimum of 15.0. O2: stale release merged manifest. O3: README pending list missing the demo account and release signing. 11 knowledge-file flags for /improve. |

### Round 2 (HEAD `fa59517`, CI run 47667977764 green)

The coordinator sent the blocking items plus the cheap non-blocking items, since a round was happening anyway:
- D1
- U1-U5
- S1 (security LOW-1)
- X1-X3 (UX items 3, 2, 5)
- X4 (store O3)

The builder changed only those items: 23 non-factory files, +455 / -52.

| Reviewer | Verdict | Notes |
|---|---|---|
| Database | PASS | D1 fixed: `logServerErrorDetail: false` in the common `application.yml` section, as a driver property rather than in the JDBC URL. `DuplicateEmailIntegrationTest` runs on real Postgres with `OutputCaptureExtension`. It asserts the violation *was* logged, so the negative assertions are not vacuous, and it covers the CHECK-violation vector too. The build ran a negative control: both tests fail with the property forced back to `true`. A 12-way compose race returned 1x 201 and 11x 409 with 0 email hits. |
| Security | PASS | S1 fixed: HS256 is required on both the valid and the expired path, with HS384/HS512 tests. LOW-2 is closed by D1. |
| UI | PASS | U1-U5 resolved. Dark theme of the outlined fields not verified; there are no dark screenshots. |
| UX | PASS | X1-X3 and U5 fixed. Minor regression: Log out no longer shows a spinner. |
| Code | PASS | 🟢 only: an unused `AppTextField` default constructor, `autocorrect` changed on the name field, a test name that overstates what it checks. |
| Performance | PASS | No regression. The HS256 check allocates nothing. |
| Store-compliance | PASS | O3 closed. New O4: the iOS privacy manifest is missing from README pending. Round-1 flags are queued at `factory/backlog.md:9-10`. |

**Result**: 7/7 PASS. APPROVED. The approver checked CI itself (`gh run view`), confirmed 0 behind / 22 ahead, spot-checked carry-forward items 4.1-4.4 in source, and accepted the one UNVERIFIED step (Swagger UI "Authorize" click) with reasons.

## What Went Wrong

### Product issues that caused round 2

1. **D1: email in the application log on a unique-index violation (the only blocking defect).**
   - **Mechanism**: pgjdbc's default `logServerErrorDetail=true` copies the server DETAIL (`Key (lower(email))=(...)`, or `Failing row contains (...)` with the password hash) into the exception message. Hibernate's `SqlExceptionHelper` logs that at ERROR *before* Spring translates the exception. The app's own code logged nothing wrong. The leak sat in a library layer below it.
   - **Why the spec did not prevent it**:
     - The spec had the right rules:
       - §5.4 "Never log emails, passwords or tokens"
       - §5.4 step 2 names the `DataIntegrityViolationException` race path
       - the knowledge rules database.md:152 and security.md:66
     - But the spec's test table (spec.md:373) asked only for an `AuthServiceTest` unit test with a **mocked** `DataIntegrityViolationException`. A mock cannot show what the driver and ORM log.
     - The spec did not list driver or ORM error-detail settings as part of "never log PII".
   - **Why the tests did not catch it**:
     - `SchemaMigrationIntegrationTest` tested case-insensitive uniqueness through `JdbcTemplate`, not Hibernate, and captured no log output.
     - The round-1 log-hygiene greps (build.md §6) used the happy-path flows. They never triggered the race, so the leaking path never ran.
   - **Root cause**: "never log X" was verified only by grepping logs from flows that did not exercise error paths, and by mocked unit tests. No step drove the *error paths* through the real driver and ORM with log capture.
   - **Rule status**: existing rules (database.md:152, security.md:66) were applied in spirit but are too abstract to point at the mechanism. They say what never to log, not where the hidden log sources are.

2. **UI U1-U5: shared-field duplication and small consistency items.**
   - The Email field config (keyboard type, autocorrect, autofill hints, input action) was hand-copied across Login and Register, and the Name field was hand-built too. That contradicts flutter SKILL §11 ("extract anything reused in 2+ places") and §14 ("configure fields through one shared field widget").
   - **Why the spec did not prevent it**: spec §6.2's file list named the shared widgets explicitly (`password_field.dart`, `form_error_banner.dart`) but listed no shared text field. The builder followed the file list literally and built the plain fields inline.
   - **Root cause**: when a spec enumerates files, unlisted shared widgets are not created, and the SKILL rule did not override the explicit list.
   - The other UI items (no `inputDecorationTheme`, title pattern mismatch, a duplicated app-name constant, Home button emphasis) are polish. None of them broke a rule.

3. **Overlap: security LOW-2 vs database D1 (same root cause, different severity).**
   - Both reviewers identified `logServerErrorDetail=true` and cited the same two rules.
   - **Security** analysed the CHECK-constraint path ("cannot happen today, bean validation matches every DB constraint") and rated it LOW / PASS.
   - **Database** analysed the *unique-index race* path, which spec AC1b names as a required, reachable path, and rated it MEDIUM / blocking, with a concrete test design.
   - Security's suggested fix ("set `logServerErrorDetail=false` on the JDBC URL") would not have worked in tests: the URL is env-composed and replaced by `@ServiceConnection`. The database reviewer caught this and specified the Hikari `data-source-properties` route.
   - The difference came down to **reachability analysis**: security checked one trigger path, database checked all of them. Without the database reviewer, D1 would have shipped as a LOW follow-up.

### Process issues (orchestrator-observed)

4. **(a) Round-1 UX and UI reviewers did not write their output files.** They returned the review as text instead.
   - The UI reviewer said system rules forbid report files. The likely source is the generic harness note given to subagents ("Do NOT Write report/summary/findings/analysis .md files"), which conflicts with the reviewer's own contract ("Write only to your assigned output file").
   - Both agents *do* have the Write tool (`.claude/agents/reviewer-ui.md:4`, `reviewer-ux.md:4`). This is not a repeat of job 001's missing tool grant: the tool was there, but the instructions conflicted.
   - The orchestrator recorded both reviews verbatim with an HTML provenance comment (`round-1/review-ui.md:3`, `review-ux.md:3`). No content was lost.
   - Round-2 prompts said "you MUST create this file with the Write tool", and every reviewer complied.
   - The other five reviewers wrote their files in round 1. Only the two `model: sonnet` / `effort: medium` design reviewers failed; whether model tier matters is unknown.

5. **(b) The UI reviewer gave CHANGES while labelling every finding 🟡 / non-blocking** ("FINDINGS (all 🟡, none blocking)").
   - The orchestrator recorded the verdict as given and treated it as CHANGES.
   - The agent template itself is ambiguous. Its CHANGES example mixes a 🔴 with a 🟡 "update in next implementation" (`reviewer-ui.md:48-61`). No rubric states that CHANGES requires at least one blocking finding, or what 🟡 means for the verdict.
   - Effect: this verdict alone did not force a round (D1 did), but it put five optional polish items into the last allowed round.

6. **(c) The builder hit an API rate limit mid-round** and was resumed through SendMessage. This worked with no lost work visible in build.md, but resuming depends on the orchestrator noticing the stall. The flutter-factory skill documents SendMessage for continuing a builder (`.claude/skills/flutter-factory/SKILL.md:63`), but not for recovering from a rate limit.

7. **(d) A debug APK build run mid-edit failed** on `GeneratedPluginRegistrant.java` (missing `fluttersecurestorage`, `jni`, `jni_flutter`).
   - Cause: `flutter_secure_storage` had been added to `pubspec.yaml` and the registrant regenerated, but `flutter pub get` had not yet resolved the transitive plugins.
   - Fix: `flutter pub get`, then rebuild, with no code change (build.md:108-110).
   - This is an environment/ordering issue, not a code defect. It cost a diagnosis cycle. The store reviewer later had to reason about merged-manifest timestamps to tell stale artifacts from fresh ones (review-store-compliance r1 "Merged release manifest caveat").

8. **(e) Commit `7f2cbe4` does not compile on its own.** `core/router/app_router.dart` references screens added only in `230f77c`.
   - The builder disclosed it (build.md:21), code review flagged it, and the approver noted it as merge guidance.
   - It breaks `git bisect` across that commit.
   - Rule status: swe-conventions.md:84 "One logical change per commit" exists but says nothing about each commit building.

9. **(f) build.md cannot contain its own CI run id.**
   - Every round's build.md says "the run for the build.md commit is reported in the hand-off" (build.md:157, :615).
   - The approver had to verify the final run itself (47667977764 on `fa59517`) and diff `fa59517..HEAD` to prove that later commits touched only `factory/`.
   - This was handled correctly, but by hand, in every round.

### Environment

10. **Docker Desktop's engine went down mid-task** (the `dockerDesktopLinuxEngine` pipe was missing). The builder restarted it without killing Java or Gradle (build.md:111).
11. **The first-time Gradle 9.5 download was still running in the background.** request.md pre-warned about it, with explicit "don't kill, record pending" instructions, which the builder followed.
12. **No iOS build** (Windows host). Store O1 (deployment target) is deferred to the first macOS build.

### Not verified (accepted by the approver)

- Swagger UI "Authorize" click-through. AC1 was accepted from the API-docs test, the curl transcript and the `SecurityConfig` analysis. Carried forward as item 19.
- Dark theme of the round-2 outlined fields (no dark screenshots).
- TalkBack behaviour (UX r1 did not test on a device).
- BCrypt timing on the deploy host.

## What Went Right

- **The job-001 carry-forward loop worked end to end.**
  - Job 001's decision items 1-4 were copied into request.md as acceptance criterion 4.
  - The builder ticked each one with file:line pointers.
  - Security, code and database confirmed them independently.
  - The approver spot-checked 4.1-4.4 in source.
  - Every item was done in the first round.
  - This was job-001 lesson B10, applied manually by the orchestrator.
- **Real-Postgres tests from the first table on** (job-001 lesson A10): `SchemaMigrationIntegrationTest` + `AuthFlowIntegrationTest`, with no `disabledWithoutDocker`, so a missing Docker fails loudly. They ran locally (JDK 21 image + Docker socket) and in CI. This infrastructure is what made the D1 test cheap to add in round 2.
- **High-quality D1 fix**:
  - a negative control showing the test fails without the fix
  - an "assert it was logged" guard against vacuous passes
  - coverage of a second vector (the CHECK violation)
  - an end-to-end 12-way race on compose
  - This is a reusable pattern for any "X never appears in logs" requirement.
- **Security core was right first time**: atomic compare-and-set rotation, committed reuse revocation (`noRollbackFor`), dummy-hash timing equalisation, and the over-72-byte BCrypt guard. Security, code, database and performance all verified these independently, and none needed rework.
- **Database reviewer depth**: it traced the leak through pgjdbc, Hibernate and Spring, chose the correct config location given `@ServiceConnection`, and designed the test. The fix was one config line plus one test class.
- **Evidence quality**: curl transcripts with DB rows, emulator screenshots for 9 flows including reuse-kills-session, log-hygiene greps across 6 sources, CI run links, and an explicit UNVERIFIED label on the Swagger click. The approver could verify every AC without re-running anything except `gh run view`.
- **Round-2 scope discipline**: the builder changed only the listed items (build.md "Round 2" table: item → commit → test → evidence) and recorded every non-implemented note under "Deferred". No reviewer found a regression.
- **Store scope gating** (from job 001) held again: account deletion and the other release blockers stayed "pending", not CHANGES, and the store reviewer still produced a full pending table and 11 /improve flags.
- **Orchestrator recovery** from the missing review files (verbatim recording with a provenance comment) kept the round moving without inventing content.
- **request.md pre-warnings** (host JDK 17 → container, Testcontainers socket mount, Gradle download, "never push to main", Material import path) prevented several environment detours that cost time in job 001.

## Reviewer Observations

- **Database**: "The fix is one config line plus a test." It also warned that putting the setting in the JDBC URL would be lost in tests. The Postgres *server* log still prints DETAIL (`log_error_verbosity`), which is the one remaining PII-in-logs vector.
- **Security**: rated the same mechanism LOW because "bean validation matches every DB constraint". It did not consider the unique-index race path.
- **UI**: "No shared text-field widget ... SKILL §11 says extract anything reused in 2+ places, and §14 says configure fields through one shared field widget." It gave verdict CHANGES with all findings 🟡.
- **UX**: "Splash error title and text are developer-oriented ... 'Check that the backend is running' means nothing to an end user." Fixed in round 2 (X2).
- **Code**: the `7f2cbe4` commit only affects `git bisect`. Squash, or keep the commits adjacent.
- **Store-compliance**: "Both store files were written from memory ... 'Last verified' dates do not reflect real verification." This is the same finding as in job 001, and the files are still not fixed (the /improve item is queued, not run).
- **UI and UX overlap**: both independently flagged the Home "Hi, " rendering and the Log out button emphasis (UI U5, UX 7).

## Recurring Issues vs Job 001

| Theme | Job 001 | Job 002 | Status |
|---|---|---|---|
| Agent output contract failures | spec-writer lacked the Write tool (tool grant) | UI/UX reviewers had Write but returned text (instruction conflict) | **Recurring (2 jobs)**, different mechanism, same symptom: agent output not persisted where the pipeline expects it |
| Credentials/PII reaching logs | Forward risk: debug dio body logging (security) | Fixed (carry-forward 4.1). New vector: driver/ORM error detail (D1), plus Postgres server DETAIL still open | **Recurring (2 jobs)**: each job found a different *hidden* log source |
| Store knowledge files stale/unverified | Target API 34 vs 36, fabricated dates, 7 flags | Same files still stale; 11 flags; still queued in backlog | **Recurring (2 jobs)**; /improve item not yet run |
| UI duplication / missing shared tokens or widgets | Spacing tokens private to one file; duplicated error strings (UI, UX, code) | Duplicated Email/Name field config; duplicated `'Voxa'` constant and scaffold frame | **Recurring (2 jobs)** |
| Dark theme not verified on a device | Not rendered on a device | No dark screenshots of the new outlined fields | **Recurring (2 jobs)** |
| iOS deployment target | Predicted by store review | O1: still 13.0 vs 15.0, deferred to the first macOS build | **Recurring**, environment-bound |
| Manual "UNVERIFIED" items accepted with reasons | Zero-edit compose, GitHub CI not run | Swagger UI click | Recurring, pattern working as intended |
| Host environment flakiness | Emulator snapshot hang, port 5432 conflict | Docker Desktop engine down, Gradle download in progress, rate limit | Recurring, not job-specific |
| Pre-job precondition gaps (missing docs, no git, tool grants) | 5 interventions | None observed; job-001 retro fixes (`6606f3c`) held | **Resolved** |

## Candidate Lessons for Improvement Cycle

Generalization test applied to each candidate: *would this help a different future job (another stack, another feature)?* Each is tagged with its evidence level. Two-job recurrences meet the /improve "2+ jobs" bar.

### A. Knowledge-rule candidates

1. **"Never log PII/credentials" must include library-generated logs.** Driver, ORM and framework error messages can embed row data or bound values: pgjdbc `logServerErrorDetail`, Hibernate `SqlExceptionHelper`, framework exception handlers that log full exception chains. Turn off server-detail propagation in the driver, and verify with a test.
   - **Scope**: `[db]` / `[backend]`. **File**: `knowledge/database.md` (extend "Never log PII", line 152) and `knowledge/security.md` (line 66, cross-reference).
   - **Generalization**: yes. Any app using a SQL driver with constraint-violation errors.
   - **Evidence**: job 002 D1. Logging-leak theme recurring across 2 jobs (001 body logging, 002 driver detail). **Primary source needed**: the pgjdbc connection-properties doc for `logServerErrorDetail` (fetch and cite before adoption).
2. **A "never appears in logs" requirement needs an integration test that drives the error paths through the real stack with log capture.** The test must assert that the event *was* logged (non-vacuous), assert that the sensitive values are absent, and be shown to fail without the fix (negative control). Greps of happy-path runs are not enough.
   - **Scope**: `[all]` testing. **File**: `knowledge/swe-conventions.md` (testing section) and `knowledge/security.md` (logging section).
   - **Generalization**: yes. Any feature with a no-secrets-in-logs criterion, which will be most future Voxa stages (chat, AI keys, images).
   - **Evidence**: job 002 D1; mocked-only coverage at spec.md:373 missed it.
3. **Postgres server-side `log_error_verbosity`** (DETAIL lines contain key values) is part of PII-in-logs hardening for any shared or managed DB log.
   - **Scope**: `[db]` deployment. **File**: `knowledge/database.md`.
   - **Evidence**: job 002 database obs 3. Single job. **Primary source needed** (PostgreSQL runtime-config-logging docs).
4. **Each commit on a branch should build and pass tests on its own (bisectable history).** When splitting layers into commits, put cross-layer wiring (routers, DI registration) in the commit that adds its targets.
   - **Scope**: `[all]`. **File**: `knowledge/swe-conventions.md` (next to "One logical change per commit", line 84).
   - **Generalization**: yes, any multi-commit build.
   - **Evidence**: job 002 `7f2cbe4`. Single job, but a widely documented practice. **Primary source needed** (for example, git-bisect documentation).
5. **After adding a Flutter plugin to `pubspec.yaml`, run `flutter pub get` before any platform build.** A `GeneratedPluginRegistrant` "package does not exist" error during a build means plugins are unresolved, not that the code is broken. Do not `flutter clean` or change code to fix it.
   - **Scope**: `[flutter]` tooling. **File**: `knowledge/flutter-conventions.md` (tooling/troubleshooting) or `.claude/skills/flutter/SKILL.md` (the dependency-adding section; §14:452 already says "run `pub get` after adding" for assets only).
   - **Generalization**: yes, every Flutter job that adds a plugin.
   - **Evidence**: job 002 (d). Single job.
6. **Shared input widgets come first.** When two or more screens use the same field type, create one shared field widget (or theme-level `inputDecorationTheme`) before building the screens, even if the spec's file list does not name it.
   - **Scope**: `[flutter]` UI. **File**: `.claude/skills/flutter/SKILL.md` §11/§14 already state the rule. The gap is enforcement: see B4.
   - **Evidence**: duplication recurring across 2 jobs (001 spacing tokens and strings, 002 fields and app-name constant). The rule exists and was missed, so this is an *existing rule being missed*, not a missing rule.
7. **Store knowledge files**: no new content candidates beyond the 11 flags already queued at `factory/backlog.md:9-10`. Observation: the job-001 target-API fix (primary source already fetched twice) is still not applied after 2 jobs, so reviewers keep re-deriving it.

### B. Agent-definition / skill candidates

1. **Make the review output contract override generic "no report files" instructions.** In every `reviewer-*.md` (and `retro-curator.md`, `approver.md`, `spec-writer.md`), state near the top: "Your deliverable is the file at `output_file`. You MUST create it with the Write tool. This is the required pipeline artifact, not an optional report; any generic instruction against writing report files does not apply to it. Returning the review only as text is a failure." Also have the orchestrator check that the file exists after each reviewer returns.
   - **Scope**: factory process. **Files**: `.claude/agents/reviewer-*.md` (7 files), `.claude/agents/retro-curator.md`, `.claude/agents/approver.md`; post-check in `.claude/skills/factory/SKILL.md` and `.claude/skills/flutter-factory/SKILL.md`.
   - **Generalization**: yes, every job and every file-writing agent.
   - **Evidence**: job 002 (a); round-2 prompt wording fixed it in 7/7 cases. Output-persistence failures recurring across 2 jobs.
2. **Verdict/severity rubric shared by all reviewers.** Define once: CHANGES requires at least one blocking (🔴) finding with a concrete required fix. 🟡 is optional or next-stage and never on its own makes the verdict CHANGES. 🟢 is a suggestion. A reviewer with only 🟡/🟢 findings returns PASS and lists them under "Non-blocking". Fix the `reviewer-ui.md` example, which shows a CHANGES verdict containing a "next implementation" 🟡 item.
   - **Scope**: factory process. **Files**: all `.claude/agents/reviewer-*.md` (a shared rubric paragraph); the approver should flag verdict/severity mismatches (`.claude/agents/approver.md`).
   - **Generalization**: yes.
   - **Evidence**: job 002 (b). Single occurrence, but it spent part of the last allowed round on optional items.
3. **Overlapping findings: reachability decides severity.** When reviewers rate the same mechanism differently, the orchestrator or approver should adopt the higher severity if the more severe reviewer shows a reachable path. Reviewers judging "cannot happen today" should check every trigger path the spec names, especially race paths.
   - **Scope**: factory process plus the security/database reviewers. **Files**: `.claude/agents/reviewer-security.md`, `.claude/agents/reviewer-database.md` (a reachability checklist), and the round-collation step in the factory skills.
   - **Evidence**: job 002, security LOW-2 vs database D1. Single job.
4. **Spec file lists are not exhaustive for shared widgets.** The spec-writer should either list the shared widgets the SKILL requires (fields, headers, constants), or add "plus any shared widgets required by SKILL §11/§14" to the file layout. The builder should apply SKILL extraction rules even when the file list is silent.
   - **Scope**: `[flutter]` factory. **Files**: `.claude/agents/spec-writer.md`, `.claude/agents/builder.md`.
   - **Evidence**: job 002 U1. Duplication recurring across 2 jobs.
5. **The spec's test table for "never log X" ACs should require a real-stack log-capture test for each named error path**, not only mocked unit tests (applies lesson A2 at spec time).
   - **Scope**: factory process. **File**: `.claude/agents/spec-writer.md`.
   - **Evidence**: job 002 D1; spec.md:373 asked only for a mock.
6. **CI run id for the final build.md commit.** Options to evaluate:
   - (i) build.md records CI for the last *code* commit, and the orchestrator appends the head run id to `board.json` or decision.md after pushing
   - (ii) the CI workflow ignores `factory/**`-only commits (`paths-ignore`), so the last code commit's run is authoritative and the approver only needs to verify `git diff --stat <code-head>..HEAD -- . ':!factory'` is empty

   Either way, document it in `.claude/agents/builder.md` and `.claude/agents/approver.md` so it is no longer re-solved by hand.
   - **Evidence**: job 002 (f), handled manually in both rounds. Single job, but structural: it will recur in every job.
7. **Rate-limit resume procedure.** Document in the factory skills: if a builder or reviewer stops on an API rate limit, resume the *same* agent with SendMessage (keeps context), and record the interruption in build.md. Never spawn a fresh builder mid-round.
   - **Scope**: factory process. **Files**: `.claude/skills/factory/SKILL.md`, `.claude/skills/flutter-factory/SKILL.md`.
   - **Evidence**: job 002 (c). Single job.
8. **Builder: no platform builds mid-edit.** Run builds or emulator checks only after a coherent change set is complete and dependencies are resolved. If an orchestrator-side build fails mid-edit, hand the error to the builder rather than diagnosing in parallel.
   - **Scope**: factory process. **File**: `.claude/agents/builder.md`; orchestrator guidance in the flutter-factory skill.
   - **Evidence**: job 002 (d). Single job.

### C. Positive patterns to keep (candidates to codify)

1. **Copy decision.md carry-forward items into the next request as acceptance criteria.** Done by hand in job 002; it worked 100%. Candidate to automate in the factory skills (job-001 lesson B10; now 2 jobs of evidence).
2. **Negative-control tests for security and logging fixes** (the test fails with the fix reverted, and the run is recorded in build.md). Candidate for `.claude/agents/builder.md` and the reviewer checklists.
3. **Round-2 build.md table (item → commit → test → evidence) and an explicit "Deferred" list.** Reviewers verified the fixes quickly from it. Candidate for the `builder.md` round-N template.
4. **request.md "orchestrator notes" pre-warning about environment hazards** (JDK, Docker socket, Gradle download, no push to main) cut environment detours compared with job 001.

## Blockers / Escalations

None. APPROVED after one rework round, fast-forward merged to main at `feeb0b4`.

## Carry-Forward Items for Stage 3 (from decision.md)

Release blockers (store / security; none blocks a stage):
1. In-app account deletion (App Store + Play, plus the Play web deletion link), proposed for stage 8 (`DELETE /api/v1/me`, FK cascade). Hard release blocker.
2. Privacy policy plus Play Data safety and App Store App Privacy declarations (email, display name).
3. App Review demo account; credentials go in the submission notes only, never in the repo.
4. Release signing with an upload key (Play App Signing); release currently uses the debug key (`mobile/android/app/build.gradle.kts:32`).
5. HTTPS for release builds and an explicit `SPRING_PROFILES_ACTIVE=prod` (the `dev` default accepts the placeholder secret).
6. Commit iOS deployment target 15.0 from the first macOS build (store O1).
7. Add the app-level `ios/Runner/PrivacyInfo.xcprivacy` to README "Pending before release" (store O4).
8. Android auto-backup exclusion rules for flutter_secure_storage data (security INFO-4).
9. A freshly built release merged-manifest check (`flutter build appbundle --release`) before the first upload (store O2).

Database / backend:

10. Postgres server `log_error_verbosity=terse`, before any shared or managed DB logging.
11. Refresh-token purge job plus an `expires_at` (partial) index.
12. Per-user revoke race: serialize per user if it matters.
13. Register runs as two transactions; revisit with item 12.
14. Pin the Postgres minor version or digest; define a backup/restore strategy before deployment.
15. Re-measure BCrypt(12) on the deploy host (comments say about 0.25 s; about 0.5 s measured locally).

Mobile:

16. In-memory write-through cache in front of secure storage, from stage 3 (`auth_interceptor.dart:49`). **Directly relevant to stage 3**, which adds many authenticated calls.
17. APK size baseline (`flutter build apk --analyze-size`).
18. UX/UI deferrals:
    - read-only (not disabled) fields while loading
    - clear the login banner when a field is edited
    - `go` vs `push` between Login and Register
    - `keyboardDismissBehavior` and scroll-to-first-error in `AuthFormLayout`
    - dark-theme screenshots of the outlined fields

Verification:

19. Swagger UI click-through: Authorize, then `GET /api/v1/me` → 200.
20. Rate limiting, brute-force protection and login lockout remain scheduled for stage 8.
21. Store knowledge-base flags queued at `factory/backlog.md:9-10` for `/improve`.

Not in decision.md, from reviewer 🟢 notes (optional, for the stage-3 builder to consider):
- the `_endSession` double emit
- the broad `on Object` in `_refresh`
- a stale in-flight `TOKEN_INVALID` ending a fresh session (compare the sent token with the stored one)
- the unused `AppTextField` default constructor

The `TOKEN_INVALID` edge becomes more likely once stage 3 adds concurrent authenticated requests.

## Questions for Next Improvement Cycle

- Where does the generic "do not write report files" instruction come from in subagent prompts, and can the factory override it reliably in the agent definitions? Or should the orchestrator always say "MUST Write" in the spawn prompt, as round 2 did?
- Should a verdict/severity mismatch (CHANGES with no blocking finding) be treated as PASS by the orchestrator, sent back to the reviewer, or escalated?
- When a round 2 is triggered anyway, should non-blocking polish ride along, as here, given that round 2 is the last allowed round and any regression would force ESCALATE?
- Should the security and database reviewers share a "reachability of every named error path" checklist, or should overlap be resolved at collation time?
- Is the store-file correction (target API 34 → 36, primary source fetched twice) overdue for a direct /improve run, rather than waiting in the backlog behind feature work?
- Should CI skip `factory/**`-only commits, or should the orchestrator own recording the head CI run?
- Dark-theme verification has been skipped in 2 jobs. Should the emulator evidence step require one dark-mode screenshot per new screen?

## Metrics

- **Rework rounds**: 1 (the maximum is 2; round 2 was the last allowed)
- **Reviewers**: 7.
  - Round 1: 5 PASS, 2 CHANGES (database, UI).
  - Round 2: 7 PASS.
- **Blocking findings**: 1 true blocking (D1). The UI CHANGES had 0 findings labelled blocking.
- **Items fixed in round 2**: 12 (D1, U1-U5, S1, X1-X4), all verified. 0 remaining blocking.
- **Non-blocking notes deferred**: about 21 decision carry-forward items, plus about 5 reviewer 🟢 notes outside decision.md.
- **Tests**:
  - backend 130 → 133 (+2 `DuplicateEmailIntegrationTest`, +1 `JwtServiceTest`)
  - mobile 113 → 122
  - 3 real-Postgres integration classes
  - local runs plus GitHub CI green (final run 47667977764 on `fa59517`)
- **Diff size (non-factory)**: 146 files, +8253 / -278. Round 2: 23 files, +455 / -52. 22 commits on the branch before the decision commit.
- **Carry-forward from job 001**: 4/4 acceptance items plus guidance items 5-6 done in round 1.
- **Timeline (commit times)**:
  - request 2026-12-06 00:06
  - spec 00:16
  - round-1 build.md 17:15
  - round-1 reviews 17:22
  - round-2 build.md 17:34
  - decision 17:42

  All on the same day. Most elapsed time was in the round-1 build, which included the Gradle download, the Docker Desktop restart and the rate-limit stall.
- **Orchestrator interventions**: 4
  - recorded 2 reviews verbatim
  - resumed the builder after a rate limit
  - ran the debug APK build that failed mid-edit
  - added "MUST Write" to the round-2 prompts
- **Environment interventions**: 2 (Docker Desktop restart, `flutter pub get` before rebuild)
- **Knowledge base rules applied**:
  - database: never log PII (database.md:152; *violated then fixed*), add constraints, index WHERE columns, every schema change is a migration, transactions short, never store raw passwords, no unbounded queries
  - security: never log credentials (security.md:66), parameterized queries
  - backend-performance: connection pooling, N+1 prevention, Cache-Control, load test before production (note)
  - flutter-conventions + SKILL: layering, minimize rebuilds, §11/§14 shared widgets (*missed, then fixed*), §17 refresh anti-patterns
  - store files: permissions, cleartext, sign-in rules, account deletion (pending)
- **Knowledge base rules overridden or N/A**:
  - database.md:16 BIGINT ids (UUID accepted for `users.id`)
  - database.md:66 reversible migrations (forward-only by decision)
  - security.md:30 account lockout (deferred to stage 8 per spec §5.4, because per-account lockout enables denial of service and enumeration)
  - store-google-play.md target API 34 (stale, still)

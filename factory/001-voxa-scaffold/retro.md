# Retro: Job 001-voxa-scaffold (Voxa stage 1: Scaffold + Health Check)

**Date**: 2026-12-05
**Result**: APPROVED (fast-forward merged to main)
**Rework rounds**: 0 (round 1 → 7/7 PASS → approved)

## What Was Attempted

Build-order step 1 of the Voxa project: a monorepo skeleton with a Spring Boot 3.x / Java 21 backend (health endpoint, global error shape, permit-all security marked TODO, Flyway V1 empty baseline, Swagger, multi-stage Dockerfile), docker-compose with Postgres 16, a Flutter app (Riverpod, go_router, dio, data/domain/presentation) whose temporary Splash screen calls the health endpoint, a GitHub Actions CI workflow, and a stage-1 README.

Acceptance criteria (request.md, refined into testable sub-criteria in spec.md):
1. `docker compose up` works with only a `.env` copied from `.env.example`
2. `GET /api/v1/health` returns 200 `{status, version, time}`; Swagger shows it
3. On the Android emulator: "Backend connected", error + Retry when the backend stops, Retry recovers
4. One backend `@WebMvcTest` for health; one Flutter widget test for the Splash success/error states
5. `flutter analyze` clean; CI passes
6. No secrets committed; `.env` git-ignored
7. Store-compliance baseline only (ids, name, min/target SDK, iOS deployment target); everything else marked pending

## Review Summary

### Round 1

| Reviewer | Verdict | Blocking issues | Non-blocking notes (count / most important) |
|---|---|---|---|
| Code | PASS | None | 5. Most important (🟡): `retry()` catches only `AppException`, so any other error leaves the state stuck at `AsyncLoading`; `build()` and `retry()` handle errors differently. Others: a duplicated generic-error string, duplicated status→code/message branching, `@Value` used twice, unused `statusCode` params. |
| Security | PASS | None | 8 later-stage notes. Debug `LogInterceptor` logs request/response bodies, so it will capture credentials once auth exists. `JWT_SECRET` placeholder or short-key acceptance. Default profile `dev` fails open. Swagger enabled in prod. Backend published on 0.0.0.0. Release base URL/signing. Actions/images not pinned by SHA/digest. ConstraintViolation messages expose the property path. |
| Database | PASS | None | Spring's lenient placeholder binding means "fail fast" on missing env vars is only partly true outside compose (the literal `${JWT_SECRET}` could become a signing key). No CI migration test. Alpine vs Debian collation drift. Stage-2 schema guidance. Backups. |
| Performance | PASS | None | 8 notes (N1–N8), all deferred: layered jar extraction, JVM `MaxRAMPercentage`, incomplete `go-offline`, no backend compose healthcheck, a shorter splash timeout for stage 2, webflux on the classpath, compression/caching, pagination/N+1. |
| UI | PASS | None | 5 🟡. Spacing tokens are private to one file. Error title and body nearly duplicate each other. The title jumps vertically between states. No component themes. No `semanticLabel` on icons. Dark theme was not checked on a device. |
| UX | PASS | None | 4 🟡. No `Semantics`/liveRegion for state changes. Near-duplicate error title/body. Terse Windows note in the README. Hardcoded English (deferred). |
| Store-compliance | PASS | None | Independently re-fetched the Play target-SDK page and confirmed API 36. Flagged 7 knowledge-file defects for /improve (see below). Release signing still uses the debug key (pending). |

**Result**: All 7 PASS in round 1 → APPROVED. No rework round.

### Approver carry-forward (decision.md)
Items 1–4 are to become explicit stage-2 acceptance criteria:
1. Debug body logging must not capture credentials.
2. Validate `JWT_SECRET` at startup through `@Validated @ConfigurationProperties`, rejecting the placeholder and keys under 256 bits.
3. Make `retry()` error handling consistent (`AsyncValue.guard` or a final catch) and add a test for it.
4. Add a real-Postgres Flyway + `ddl-auto: validate` test in CI starting in stage 2.

Items 5–6 are guidance: schema guidance, and trimming the ConstraintViolation path.

Pre-deployment / human follow-ups:
- first push and a real GitHub Actions run
- the zero-edit `.env` path on a clean host
- a dark-theme check on a device
- the Flutter SDK upgrade decision (3.35.4 vs stable 3.50.2)
- Gemini model IDs
- prod hardening (required profile, Swagger, 127.0.0.1 bind, https base URL, signing, SHA pinning)

## What Went Wrong

No reviewer found a blocking defect in the product. The friction was in the **factory environment and the knowledge base**, not the build.

### Before the job started (orchestrator-observed)

1. **The referenced project spec was missing.** request.md pointed to `docs/voxa-spec.md`, which did not exist. Someone had to supply it before spec-writing could start.
   - Root cause: no check that the documents a request references actually exist before the job starts.
2. **The repo was not a git repository.** The branch/merge/diff workflow assumes git, so the repo had to be initialized first.
   - Root cause: no repo-precondition check at job start.
3. **The spec-writer agent lacked the Write tool**, so it could not write `spec.md` itself.
   - Root cause: agent tool grants don't match the agent's output contract, and nothing checks this.
4. **The host had JDK 17; the job required Java 21.** This was solved by building and testing in the `maven:3.9-eclipse-temurin-21` image (decided in request.md and carried into spec/build). It worked well. The same toolchain image is used locally, in the Dockerfile build stage, and in CI.
   - Root cause: no toolchain-version precheck. The fix depended on the orchestrator noticing the mismatch.
5. **`builder.md` and `CLAUDE.md` still say `npm test`** (Node/TypeScript template). Spec §4.6 had to override this for this job only, and build.md records the real commands.
   - Root cause: the factory templates are stack-specific and were never adapted to this repo's stacks (Maven + Flutter). The override will be needed again in every job until this is fixed.
6. **`.claude/skills/flutter/SKILL.md` is a truncated stub.** Agents were pointed at the root `flutterSkill.md` instead. Spec, request and reviewers all had to carry this redirect by hand.
   - Root cause: the installed skill file was never checked to be complete.

### During the job

7. **Knowledge-base rules carried fake "verified" dates.** The `knowledge/*.md` files were written from memory and stamped "Last verified: 2026-12-05". The spec-writer caught this and told every agent to cite the rules but confirm concrete numbers from official sources (spec §8). This instruction prevented a real defect:
   - `store-google-play.md` says target API **34**. The official page (fetched by the builder and independently by the store-compliance reviewer on 2026-12-05) requires **API 36** for new apps and updates since 2026-08-31. A builder following the knowledge file would have shipped a non-compliant targetSdk.
   - `store-google-play.md` says min API "21" with no real source. The actual floor is the installed Flutter SDK's default (24).
   - `store-app-store.md` mislabels the App Store age rating as IARC. Apple runs its own age-rating questionnaire.
   - `store-app-store.md`: the privacy-manifest rule ("iOS 17+") is imprecise. Missing rules: the minimum Xcode/SDK for uploads, and deployment target ≥ the Flutter minimum.
   - `store-google-play.md` has no rule on release signing with an upload key.
   - Every other store rule cites generic sources with fabricated dates.
   - Two knowledge rules were overridden by the spec for this project: `swe-conventions.md` "API responses use `data`/`error` fields" (overridden by the voxa-spec error shape), and `flutter-conventions.md` "Cubit as ViewModel" (replaced by Riverpod). `database.md` "Migrations are reversible" does not fit Flyway Community, which has no undo, and was marked N/A.
8. **The automated security review flagged `.claude/settings.json` allowlists twice:**
   - a `Bash(git:*)` escape
   - over-broad Edit/Write
   - `git diff --output` (arbitrary file write)
   - `flutter test` (code execution)
   - checkout pathspecs

   A tighter version is pending human application. A factory-permissions commit (b378678) also ended up on the job branch rather than on main, so job history and factory-config history are mixed.
9. **Host port 5432 was occupied** by a native Windows Postgres service, so the unchanged `.env.example` could not start the stack on this host. The builder added an optional `POSTGRES_HOST_PORT` override (default 5432), documented it, and was honest that the **zero-edit path was not demonstrated** on this host. AC1a passed "with host caveat".
10. **Toolchain drift surfaced at build time.** The installed Flutter (3.35.4) is well behind stable (3.50.2), so the latest flutter_riverpod (3.5.0) and go_router (18.x) cannot resolve. The builder correctly did not upgrade without approval. This is now a pending human decision.
11. **Emulator friction.** The quick-boot snapshot hung "offline", and a cold boot fixed it. The builder used a standalone debug APK via `adb` rather than `flutter run`.

### Not verified (accepted by the approver as environment limits)
- GitHub Actions never ran (no remote). The workflow was linted with actionlint only.
- The zero-edit compose path was not run on a clean host.
- The dark theme was not rendered on a device.
- No iOS build (Windows host; out of scope).
- Gemini model IDs were left as `TODO-confirm-current-model-id`. The builder could not confidently confirm them from the official page and did not invent them.

## What Went Right

- **First-round approval with 7/7 PASS** and no rework. The spec was very detailed: testable sub-criteria, an explicit file layout, version-confirmation instructions, an explicit "UNVERIFIED - needs human" path for the emulator, and a split between store checks done now and checks pending. Reviewers had little room to disagree with the builder about scope.
- **The spec's "knowledge rules are unverified; confirm numbers from official sources" instruction worked.** The builder fetched the Play target-SDK page and chose 36. The store-compliance reviewer re-fetched the page independently and confirmed it. This was the single most valuable process step in the job.
- **Honest evidence reporting.**
  - build.md pasted real command output.
  - Every chosen version was recorded with its source and the date checked.
  - The builder separated "PASS" from "PASS with host caveat" and from "UNVERIFIED on GitHub".
  - It captured 6 emulator screenshots with PID-based proof that Retry did not restart the app.
  - The approver trusted it and spot-checked it (viewed screenshots, ran its own secret greps).
- **The builder verified build artifacts, not just source:** merged release/debug manifests via `aapt2 dump`, and `docs/openapi.yaml` diffed against the live `/v3/api-docs.yaml`.
- **Scope gating for store compliance** (check the baseline now, mark the rest "pending", not CHANGES) kept the store reviewer from blocking on items that belong to later stages. It still produced a full deferred-items table.
- **Docker-image toolchain** (`maven:3.9-eclipse-temurin-21`) for local build, Dockerfile build stage and CI removed the host JDK mismatch and gave identical toolchains everywhere.
- **Reviewers converged on forward-looking risks without blocking.** Security, database and code each found a stage-2 risk: body logging, lenient placeholder binding / the JWT secret, and the `retry()` inconsistency. The approver turned them into explicit stage-2 acceptance items.

## Reviewer Observations

- **Code**: "Fix the `retry()` error-handling inconsistency at the start of stage 2, when auth adds more failure paths."
- **Security**: "Track notes 1 and 3 [body logging; JWT secret validation] as explicit stage-2 acceptance items, and notes 2, 4, 6 and 7 as pre-deployment items."
- **Database**: Spring's lenient placeholder resolution means an unset `JWT_SECRET` could bind as the public literal `${JWT_SECRET}`. Handed to security and the stage-2 spec. The reviewer did not verify this at runtime.
- **Store-compliance**: "Both knowledge files were written from memory. Their 'Last verified' dates do not reflect real verification. Treat every rule as unverified." Gave 7 specific /improve flags.
- **UI and UX disagreed slightly:**
  - UX said the brand name staying visible means "the layout does not jump around".
  - UI measured the title moving from about y≈900 to y≈770 between states.

  Both are non-blocking. The disagreement shows reviewers inspecting the same screenshots with different rigor.
- **UI and UX** both independently flagged the near-duplicate error title and body, and the missing accessibility semantics.
- **All reviewers** explicitly cited the knowledge rules as "unverified seeds" and judged each one on substance, following the spec's instruction.

## Candidate Lessons for Improvement Cycle

Generalization note: this is the **first job** in the factory. Every lesson below comes from a single job. Under the /improve generalization rule, a candidate becomes a rule only when it is seen in **2+ jobs** or is backed by a **primary source**. Candidates that already have a primary source are marked as such.

### A. Candidate knowledge-rule lessons

1. **Store target-API rule is stale.** The Google Play target-API rule should state the current requirement from the official target-SDK page and cite that page, with a real fetch date.
   - Tag: single-job observation; **primary source available** (developer.android.com target-SDK requirements page, fetched 2026-12-05, "last updated 2026-12-03").
   - Evidence: the knowledge file says 34; the official page says 36 for new apps and updates since 2026-08-31.
2. **The minimum SDK rule should defer to the framework's default** rather than a fixed number with no source.
   - Tag: single-job observation; primary source available (the framework's tooling source/docs for the default minimum).
3. **App Store age rating is not IARC.** The iOS rating rule should describe Apple's own age-rating questionnaire.
   - Tag: single-job observation; needs a primary-source fetch (Apple's App Store Connect age-rating documentation) before it becomes a rule.
4. **Missing store rules:**
   - release builds must be signed with an upload key, never the debug key
   - the minimum Xcode/SDK for App Store uploads
   - iOS deployment target ≥ the framework minimum
   - clarify when an iOS privacy manifest is required

   Tag: single-job observation; each needs its primary source fetched.
5. **Rule seeds must not carry verification dates unless someone actually checked them.** Any rule with a concrete number (API levels, versions, deadlines) should carry a source URL and a real verification date, or be explicitly marked unverified.
   - Tag: single-job observation, but it affects every knowledge file. Strong candidate. Can it be confirmed by auditing all knowledge files now instead of waiting for a second job?
6. **"Migrations are reversible" conflicts with forward-only migration tools** that have no undo. Consider rewording it as "every migration has a documented forward-fix / expand-contract strategy".
   - Tag: single-job observation.
7. **Debug HTTP logging should never include request/response bodies on auth endpoints** (extends the existing "never log tokens/credentials, not even in debug logs" rule).
   - Tag: single-job observation (flagged as a forward risk, not yet a defect). Existing rule covers it in principle.
8. **Required secrets should be bound through a validated configuration class that fails fast with a clear message.** Do not rely on placeholder resolution, because some frameworks resolve placeholders leniently and can bind the literal placeholder text.
   - Tag: single-job observation; the reviewer did not verify it at runtime. Needs a primary-source check (framework docs on lenient placeholder binding) before it becomes a rule.
9. **Async retry paths should handle every error type the same way as the initial load path**, and tests should cover the retry path, not only the initial load.
   - Tag: single-job observation.
10. **Migration tests against the real database engine should start as soon as the first real table exists**, not be deferred to a final hardening stage.
    - Tag: single-job observation.
11. **Generic conventions vs project spec:** `data`/`error` response envelope and Cubit-as-ViewModel were overridden by the project spec. Should knowledge rules mark themselves as defaults that a project spec may override?
    - Tag: single-job observation.

### B. Candidate factory-process lessons

1. **Pre-job precondition check:** the referenced spec documents exist, the repo is a git repo, the required toolchain versions are present (or a container substitute is named), and the required host ports are free.
   - Tag: single-job observation; four separate precondition failures in this one job (missing spec doc, no git repo, JDK mismatch, port conflict).
2. **Agent tool grants should match each agent's output contract.** For example, an agent that must write a file needs Write.
   - Tag: single-job observation.
3. **Factory templates (`builder.md`, `CLAUDE.md`) hard-code one stack's test command (`npm test`).** Test commands should come from the job spec or a per-repo config rather than a fixed template line.
   - Tag: single-job observation; it will recur in every job until fixed.
4. **Installed skill files should be checked for completeness** (the truncated stub).
   - Tag: single-job observation.
5. **The permission allowlist needs a security pass before jobs run.** Pattern-based Bash allowlists (`git:*`, broad Edit/Write) allow escapes such as arbitrary file writes through tool flags and code execution through test runners. Factory-config commits should not land on job branches.
   - Tag: single-job observation; flagged twice by automated review.
6. **Containerized toolchains** (one image for local build, image build and CI) fixed a host-version mismatch with no drift. Should this be the default instruction when the host toolchain doesn't match?
   - Tag: single-job observation (positive).
7. **"Confirm concrete numbers from official sources, record source + date" in the spec, plus independent re-verification by a reviewer**, caught a stale rule before it caused a defect.
   - Tag: single-job observation (positive). It worked here only because the spec-writer added it by hand.
8. **An explicit "UNVERIFIED - needs human" path and "PASS with caveat" statuses** let the approver approve with confidence instead of escalating on environment limits.
   - Tag: single-job observation (positive).
9. **Scope-gated review instructions** ("check baseline now; mark the rest pending, not CHANGES") stopped reviewers from blocking on later-stage items.
   - Tag: single-job observation (positive).
10. **Reviewer findings that point forward should be routed into the next job's spec automatically.** decision.md asks that carry-forward items 1–4 become stage-2 acceptance criteria. Today this depends on someone reading decision.md.
    - Tag: single-job observation.

## Blockers / Escalations

None for the job itself. APPROVED in round 1 and fast-forward merged.

Pending outside the job:
- Tighter `.claude/settings.json` allowlist awaiting human application.
- Flutter SDK upgrade decision (3.35.4 → 3.50.2).
- First push / real CI run.
- Zero-edit compose check on a clean host.
- Dark-theme device check.
- Gemini model IDs (stage 4).
- Knowledge-file corrections (store-google-play.md, store-app-store.md) for /improve.

## Questions for Next Improvement Cycle

- Should all `knowledge/*.md` "verified" dates be removed or marked unverified now, given that one concrete rule (target API) was proven wrong? Or should this wait for a second job's evidence?
- Can the store-rule corrections go in now on primary-source evidence alone? The target-API fix has a fetched official page; the iOS age-rating fix still needs a fetch.
- Should a job-start precondition step exist (docs present, git repo, toolchain, ports, agent tool grants), or should the orchestrator keep handling these ad hoc?
- How should per-repo test commands be configured so `builder.md`/`CLAUDE.md` stop needing per-job overrides?
- Should the spec template always include the "rules are unverified; confirm numbers from official sources" instruction, or is that redundant once the knowledge files carry real verification dates?
- When reviewers disagree on non-blocking observations (UI vs UX on the title jump), should the approver reconcile them, or is that noise?
- Should carry-forward items from decision.md be copied automatically into the next stage's request?

## Metrics

- **Rework rounds**: 0
- **Reviewers**: 7 (code, database, performance, security, store-compliance, ui, ux). 7 PASS, 0 CHANGES.
- **Blocking findings**: 0
- **Non-blocking notes**: about 40 across reviewers:
  - code 5
  - security 8
  - database 5
  - performance 8
  - ui 5
  - ux 4
  - store-compliance: 3 observations plus 7 knowledge flags
- **Issues fixed vs remaining**: n/a for blocking. 6 carry-forward items assigned to stage 2 (4 as acceptance criteria). About 10 pre-deployment/human follow-ups.
- **Tests**: backend 5/5 (`@WebMvcTest`, no DB); Flutter 11/11 (4 widget + 7 data-layer)
- **Diff size**: 127 files, +5010 / -4; 11 commits on the branch (including 1 factory-permissions commit)
- **Time from first build to approval**: same day (2026-12-05)
- **Pre-job environment interventions**: 5
  - supplied the missing spec doc
  - git init
  - Write tool for the spec-writer
  - JDK 21 via Docker
  - Flutter skill redirect
- **Mid-job environment interventions**: 1 (POSTGRES_HOST_PORT)
- **Knowledge-base defects found**: 1 proven wrong (Play target API 34 vs 36), 1 mislabel (App Store age rating as IARC), 1 unsourced number (min API 21), 4+ missing or imprecise rules, and fabricated verification dates across the store files
- **Knowledge base rules applied**:
  - swe-conventions: layered architecture, DI, never commit secrets, correct HTTP status, typed exceptions, mock external deps, README current
  - security: never commit secrets, never log credentials, HTTPS (cleartext debug-only), keep dependencies up to date
  - database: every schema change is a migration; never log PII
  - backend-performance: connection pooling/timeouts
  - flutter-conventions: avoid heavy init in main, emit on meaningful change, jank prevention
  - store-google-play: target/min API, necessary permissions
  - store-app-store: permissions only when needed
- **Knowledge base rules overridden or N/A**:
  - swe-conventions `data`/`error` envelope (overridden)
  - flutter-conventions Cubit/BlocBuilder (replaced by Riverpod)
  - database "migrations are reversible" (N/A, Flyway Community)
  - store-google-play target API 34 (stale, overridden by the official source)

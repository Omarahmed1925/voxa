# Factory playbook: lessons from building Voxa

What 10 factory jobs (001 scaffold → 010 release, 2026-12-05 to 2026-12-14) taught about running the
learning software factory. Use it to upgrade an older copy of the factory (`.claude/skills/factory`,
`.claude/skills/flutter-factory`, `.claude/agents/*`, `knowledge/*`). Each lesson names the jobs that
showed it, so it meets the "2+ jobs" evidence rule of `/improve`.

Results for scale: 10 jobs merged, 0 escalations. 7 needed one rework round and none needed a second.
Final suites: backend 448 tests and mobile 776 tests.

---

## 1. Pipeline shape that worked

```
request.md → preconditions → spec-writer → builder → (UI job) visual loop
  → routed parallel reviewers (round 1) → builder rework → round 2 (CHANGES + code only)
  → approver → retro (full or one line) → squash merge → board + backlog update → push main
```

- **Squash-merge every job** into `main`, then commit the factory bookkeeping (board, backlog,
  retro log) as a second commit. Push only `main` and `release-*` tags; job branches stay local.
- **Use one git worktree per job** (`.wt/NNN`), so a spec for the next job can be written while
  the current one builds. On Windows, deep worktree paths can fail to delete (long paths or a
  locked file). Prune with `git worktree prune` and delete the folder later.
- **Treat files as the only state.** Every stage writes one file: `spec.md`, `build.md`,
  `round-N/review-<x>.md`, `decision.md`, `retro.md`. After a context reset or rate limit, the
  orchestrator resumes from those files and `board.json` alone.
- **Release jobs** run all 7 reviewers on the strongest model, over the full diff since the last
  `release-*` tag (or the root commit), with UI ≥ 90. Tag the merge `release-YYYY-MM-DD`.

## 2. Orchestrator rules to add or keep

1. **Output contract in every prompt (001, 002).** Name the exact `output_file` and say: "You MUST
   create it with the Write tool. Returning it only as a message is a failure." Then check that
   the file exists and is not empty before the next stage. If an agent returns text instead,
   record it verbatim with a provenance line. Never paraphrase it.
2. **Preconditions before a job starts (001, 003).** Check that the repo and `main` exist, that
   every referenced doc exists, that the skill files are complete, and that each agent's `tools:`
   includes `Write`. Also check that the request does not contradict what the owner wants: job 003
   had to be re-specced mid-build ("do not redesign" vs the owner wanting a design foundation).
3. **Environment preflight on every resume, not only at start (006, 007, 009, 010).** After any
   rate-limit stop or break, check Docker, the emulator or device, ports, and disk *before*
   resuming the builder. Docker Desktop and the emulator were down after every 5-hour API break.
   Use a configurable DB host port (`POSTGRES_HOST_PORT`), because Windows can reserve ports.
4. **Builder interruptions (002, 003, 005, 007, 008, 009, 010).** Resume with SendMessage to the
   same agent; do not start a fresh one. Ask the builder to make checkpoint commits and to note the
   last finished step in `build.md` before each long step (full suites, APK builds).
5. **Routing table.** code + security always. database only for migrations, entities, repos or SQL.
   performance for queries, pagination, the network layer, or list/animation widgets. ux + ui for
   any `presentation/`, theme or shared-widget change. store-compliance for manifests, plists,
   Gradle, permissions, auth/account, privacy or payments. Every skipped reviewer gets a
   `VERDICT: SKIPPED` file with one line of diff evidence.
6. **Round 2 carry-over.** Rerun the CHANGES reviewers plus code. Every other PASS carries over in
   a file whose first line is `VERDICT: PASS (carried over from round 1)`, with one line of
   `git diff --name-only` evidence that its area was untouched. **Write these files with a script
   or absolute paths.** In job 009 a `cd` put them in the job root instead of `round-2/`.
7. **A full retro is owed after every rework round (004, 005 skipped it).** Do not mark a job
   `merged` on the board until `retro.md` or a `retro-log.md` line exists.
8. **Fresh verification by the orchestrator.** Before the decision, re-run the full suites in a
   clean container yourself (backend `./mvnw verify` in `maven:3.9-eclipse-temurin-21` with the
   Docker socket for Testcontainers; mobile `dart format --set-exit-if-changed . && flutter analyze
   --fatal-infos && flutter test`). Don't trust counts quoted in `build.md`.
9. **Speed choices that were fine.** Write the next spec in parallel while the current job builds.
   Let the round-1 reviewer-ui double as visual-loop iteration 1 on small UI jobs, and record that
   on the board. **Do not** write a release spec in parallel with the job it depends on: 010's
   spec missed 009's final state.

## 3. Spec-writer lessons

- **Name the real-path test shape in the spec (002, 004, 007, 008).** Every reworked "never log X"
  or failure-mode criterion had been specced as a unit test with mocks. Specs must say: "integration
  test over the real driver / ORM / HTTP client, with a negative control".
- **An abuse line for metered, paid or irreversible features (007, 008).** For quotas, refunds,
  idempotency and disconnects, the spec asks: what if the client disconnects, replays, runs requests
  in parallel or retries? Default: charge when the provider call starts, not on delivery. Paid work
  is never interrupted on client disconnect. Job 008's AC5 ("disconnect counts 0") *was* the bypass.
- **Write the threat model for lockout and throttling before build (008, 009).** Bounded in-memory
  limiters oscillate between bypass and DoS. The commit security review flagged the throttle 5 times
  in 008 and the lockout 3 times in 009. Put security state in the DB and decide fail-open or
  fail-closed per layer in the spec. After 2 same-class flags, stop patching and escalate the design.
- **Read the highest migration number on `main` and in open worktrees (007).** Spec 007 reused V5.
- **"Everywhere" needs a list (009, 010).** A config change (iOS min version, release URL) must list
  every file it lives in, and a test asserts each one. Job 009 moved iOS 15 in 3 of 4 places, and
  the missing one (`AppFrameworkInfo.plist`) was the blocking finding.
- **Knowledge rules may be stale: confirm numbers from official pages (001).** The seeded store file
  said target API 34; the builder fetched Play's page and chose 36. That fetch was the most valuable
  step of job 001.
- **Length caps:** spec ≤ 150 lines, build ≤ 60, review ≤ 40, decision ≤ 30, retro ≤ 30. Reference
  docs instead of restating them.

## 4. Builder lessons

- **Run only the affected tests while working.** Run the full suites once before committing. Build
  the APK only if `android/` or Gradle files changed.
- **Every commit must compile on its own (002):** keep `git bisect` usable.
- **Check that the evidence shows what it claims (003).** Each screenshot shows the state its
  filename says. Recapture any shot that predates a fix it claims to show.
- **Record instruction provenance (003):** owner vs orchestrator vs mid-run note.
- **Mark unverified items as UNVERIFIED** with the reason. Never write "works" without running it.
  Owner-only items (model IDs, signing keys, store forms) go on an owner checklist, not into
  carry-forward prose.
- **Fix release-mode config, not only debug (010).** A cleartext emulator default
  (`http://10.0.2.2:8080`) reached the release build. Release builds must refuse non-https URLs,
  and a `check_manifest` tool plus tests assert it.

## 5. Reviewer lessons

- **A non-blocking finding raised by 2+ reviewers, or carried forward once, is fixed in-job (003,
  004, 005, 006 → fixed in 007, 008).** Carrying it forward let the FAB overlap and the shared timer
  lock ship. Once 007 started fixing repeats in-job, the carry-forward list stopped growing.
- **A CHANGES verdict needs a blocking item (002).** A UI review returned CHANGES with every finding
  marked non-blocking. A verdict must match its severities.
- **Reviewers state what they did not run or open (004, 006, 007).** The code reviewer often relied
  on `build.md` instead of re-running tests. The UX reviewer opened 4 screenshots. Each review lists
  "not inspected: …".
- **The reviewer checks that a test fails without the fix.** Job 004's log test was vacuous:
  `@MockBean` meant the real HTTP client never ran. The real test then found 2 more leaks.
- **Store-compliance cross-checks files against each other** (pbxproj vs Podfile vs plist; policy
  page vs app screens). Both of its blocking catches (009, 010) came from cross-checks, not from
  reading one file.
- **Cite evidence:** a screenshot filename or `file:line` for every claim. That made each decision
  checkable without re-running anything.

## 6. Recurring technical lessons (go into `knowledge/`)

| Lesson | Jobs | Knowledge file |
|---|---|---|
| Log-hygiene tests: real stack, parent loggers at TRACE, planted sentinels, presence asserts, negative control. Known leak sources: pgjdbc `logServerErrorDetail`, Hibernate `orm.jdbc.bind`/`EntityPrinter`, Spring `DefaultRestClient` body at DEBUG, dio `LogInterceptor`, `Exception.toString()` | 002, 003, 004 | security.md, database.md |
| Concurrency and disconnect acceptance criteria need a real parallel or real-HTTP test | 004, 007, 008 | swe-conventions.md |
| Never block on a shared scheduler thread. Give each stream its own deadline. Don't interrupt paid, non-idempotent work | 006, 007 | backend-performance.md |
| Security state (lockout, quota, dedupe) is durable and bounded. Never evict entries that hold failures | 008, 009 | security.md |
| High-frequency state (speech partials, streams, timers) is watched with `select`, never whole | 005 | flutter-conventions.md |
| Store: target API 36, persistent in-app privacy link, AI/third-party data disclosure, UGC report and hide, export compliance, iOS min version consistent in every file, backup exclusion of tokens | 001, 005, 009, 010 | store-google-play.md, store-app-store.md |
| Release config is asserted in every place it is set | 009, 010 | swe-conventions.md |

## 7. The visual loop

- UI is never approved from Dart source alone. Capture light, dark and 200% text screenshots of
  each changed screen on a real emulator. An independent reviewer-ui scores them against the rubric.
  Fix, recapture and repeat (max 4 iterations).
- It caught what code review missed: an error footer showing in place of loading, the FAB over
  centered content at expanded width, a dialog inset shrinking at 200% text, icons not scaling.
- **Design-direction gate:** before a job creates or changes `DESIGN_SYSTEM.md`, the owner approves
  a direction document and a specimen screen. After that gate in job 003, no later job needed
  design rework.

## 8. Environment notes (Windows host)

- Backend tests run in `maven:3.9-eclipse-temurin-21` with the repo root mounted (so OpenAPI sync
  tests see `docs/`). Mount `/var/run/docker.sock` and set `TESTCONTAINERS_HOST_OVERRIDE=host.docker.internal`.
  Use `MSYS_NO_PATHCONV=1` and `$(pwd -W)` in Git Bash.
- Start Docker Desktop and the emulator explicitly, then wait for `adb wait-for-device` and
  `sys.boot_completed`.
- Background `git push` can be lost silently. Confirm with `git ls-remote` or the CI run.
- Keep `.env` unreadable to agents (settings deny). The real-provider smoke check passes `.env` to
  compose without reading it, and greps logs for key and token patterns afterwards.

## 9. Open improvement candidates (not yet adopted)

1. Stop after 2 same-class commit-review flags and escalate the design (008, 009).
2. Run the environment preflight automatically on every builder resume (006, 009, 010).
3. Add the store knowledge gaps from §6 through an `/improve` cycle with official sources.
4. Make the visual-loop iteration 1 independent of the round-1 reviewer-ui on non-trivial UI jobs.
5. Turn owner-only items into a standing pre-release checklist file instead of decision prose.

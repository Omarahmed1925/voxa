# Software factory playbook

These are reusable rules for running a multi-agent software factory, the spec → build → review →
decide → retro loop, on any project. They come from real jobs, and each one fixed a failure that
happened more than once. Paste the relevant parts into your factory skills, agent definitions and
knowledge files.

---

## 1. Pipeline

```
request → preconditions → spec → build → (UI jobs) visual loop
  → routed parallel reviews (round 1) → rework → round 2 (CHANGES reviewers + code)
  → approver → retro (full or one line) → squash merge → bookkeeping commit → push main
```

- **One job = one branch = one worktree.** Worktrees let the next spec be written while the current
  job builds.
- **Squash-merge** each approved job, then commit the factory bookkeeping (board, backlog, retro log)
  separately. Push only the main branch and release tags; job branches stay local.
- **Files are the only state.** Each stage writes exactly one artifact: `spec.md`, `build.md`,
  `round-N/review-<area>.md`, `decision.md`, `retro.md`. After a crash, context reset or rate
  limit, the orchestrator resumes from those files and the board alone.
- **Release jobs** run every reviewer on the strongest model, over the full diff since the last
  release tag (or the root commit), with a stricter UI threshold. Tag the merge `release-YYYY-MM-DD`.
- **Protected rules:**
  - wait for all spawned reviewers;
  - at most 2 rounds, then escalate;
  - merge only on APPROVE;
  - only the orchestrator writes the board;
  - only the builder edits source;
  - a store-compliance CHANGES blocks approval.

## 2. Orchestrator rules

1. **Output contract in every agent prompt.** Name the exact output path and say: "You MUST create
   it with the Write tool. Returning it only as a message is a failure." Check that the file exists
   and is non-empty before the next stage.
   - If an agent returned the content as text instead, record it verbatim with a provenance line.
     Never paraphrase it.
   - If the file is still missing, ask the same agent once, then escalate.
2. **Preconditions before creating a job:**
   - the repo and main branch exist;
   - every referenced doc exists;
   - skill files are complete (not stubs);
   - every agent that will be spawned has `Write` in its tools;
   - the request does not contradict what the owner actually wants (ask before speccing, not
     mid-build).
3. **Environment preflight at the start and on every resume.** After any rate-limit stop or break,
   check containers, emulator or device, ports and disk before resuming the builder. Long breaks
   reliably leave the environment down. Make DB host ports configurable, because the OS may
   reserve them.
4. **Builder interruptions.** Resume the same agent with its context (send it a message) instead of
   spawning a fresh one. The builder makes checkpoint commits and writes its progress to `build.md`
   before each long step.
5. **Reviewer routing from the diff** (`git diff --name-only <base>...<branch>`):

   | Reviewer | Runs when |
   |---|---|
   | code, security | always |
   | database | migrations, entities, repositories, SQL |
   | performance | queries, pagination, network layer, list or animation widgets |
   | ux + ui | presentation, theme, shared widgets |
   | store-compliance (mobile) | manifests, plists, build config, permissions, auth, privacy, payments |

   A reviewer that doesn't run still gets a file: `VERDICT: SKIPPED` plus one line of diff evidence.
6. **Round 2:** rerun the reviewers that returned CHANGES, plus code. A round-1 PASS carries over
   unless the builder touched that reviewer's area. Write the carry-over file
   (`VERDICT: PASS (carried over from round 1)` plus diff evidence) using absolute paths or a
   script. Relative paths after a `cd` put files in the wrong folder.
7. **A retro is owed** after every rework round or ESCALATE, and on every 3rd merge. Otherwise
   append one line to a retro log. Don't mark a job merged until the retro exists.
8. **Verify fresh before deciding.** The orchestrator re-runs the full test suites in a clean
   environment. Never trust counts quoted in `build.md`.
9. **Parallelism:** writing the next spec while a job builds is safe, unless the next job depends on
   this one's final state (release jobs especially). If it does, write the spec after the merge.
10. **Owner-only items** (credentials, store forms, paid tiers, signing keys, model IDs) go on a
    standing pre-release checklist, not into carry-forward prose.

## 3. Spec rules

- **Name the test shape for risky criteria.** "Never log X", disconnect, timeout, concurrency and
  idempotency criteria require an *integration test over the real transport, driver or ORM, with a
  negative control*. Specs that asked for unit tests with mocks caused most rework.
- **Add an abuse line for metered, paid or irreversible features.** Ask what happens if the client
  disconnects, replays, runs requests in parallel or retries. Default: charge when the paid call
  starts, not on delivery. Never interrupt paid, non-idempotent work because the client left.
- **Write the threat model for rate limits, lockouts and quotas before build.** In-memory limiters
  oscillate between bypass and DoS. Keep security state durable and bounded, choose fail-open or
  fail-closed per layer in the spec, and never evict entries that hold failures. After 2
  same-class findings, stop patching and escalate the design.
- **"Everywhere" means a list.** A config change (minimum OS, base URL, SDK level) names every file
  it lives in, and a test asserts each one.
- **Check numbering against reality.** Read the highest migration number on main and in open
  worktrees before naming a new one.
- **Distrust seeded knowledge.** Confirm numbers (target SDK levels, policy deadlines) from the
  official page during the job.
- **Length caps:** spec ≤ 150 lines, build notes ≤ 60, review ≤ 40, decision ≤ 30, retro ≤ 30.
  Reference docs; don't restate them.

## 4. Builder rules

- Run only the affected tests while iterating, then the full suites once before the final commit.
  Run expensive builds (APK, IPA, Docker images) only when their inputs changed.
- Every commit compiles on its own.
- Evidence must match its claim: each screenshot shows the state its filename says. Recapture
  anything that predates a fix.
- Record where each instruction came from (owner, orchestrator, mid-run) and every interruption.
- Mark anything not run as UNVERIFIED, with the reason. Never write "works" without running it.
- Check release-mode config, not only debug. Debug defaults (cleartext URLs, emulator hosts) must
  fail loudly in release builds, and a test or tool asserts it.

## 5. Reviewer rules

- **A finding raised by 2+ reviewers, or already carried forward once, is fixed in the job.**
  Carrying repeats forward lets known defects ship. Fixing them in-job stopped the backlog from
  growing.
- **The verdict matches the severities.** CHANGES requires at least one blocking item.
- **State what wasn't inspected.** "Not run: …" and "not opened: …". The code reviewer re-runs the
  tests instead of trusting the build notes.
- **A test only counts if it would fail without the fix.** Mocked tests that bypass the real path
  are a defect.
- **Cross-check files against each other** (build config vs platform config vs privacy policy vs
  screens). Most store and config defects show up only in comparison.
- **Cite evidence** for every claim: `file:line` or a screenshot filename.

## 6. Recurring technical lessons (seed your knowledge base)

| Lesson | Area |
|---|---|
| Log-hygiene tests run on the real stack, with loggers at TRACE, planted sentinel values, presence asserts and a negative control. Typical leak sources: DB driver error detail, ORM bind/entity printers, HTTP client body logging at DEBUG, client-side HTTP log interceptors, `toString()` of exceptions | security, database |
| Concurrency and disconnect behaviour needs real parallel or real-HTTP tests | testing |
| Never block on a shared scheduler thread; give each stream its own deadline | backend performance |
| Security state (lockout, quota, dedupe) is durable, bounded, and never evicts failures | security |
| High-frequency client state (streams, partial results, timers) is watched selectively, never whole | mobile performance |
| Store readiness: current target SDK, persistent in-app privacy link, third-party/AI data disclosure, report-and-hide for generated or user content, export compliance, consistent minimum OS everywhere, secrets excluded from backups | store compliance |
| Release config is asserted in every file where it's set | release |
| Clients never call paid third-party APIs directly; keys live only on the server, and a test scans the client for provider hosts and keys | security |

## 7. Visual loop (UI jobs)

- UI is never approved from source alone. Capture real screenshots (light, dark, 200% text, every
  state) on an emulator or device. An independent UI reviewer scores them against a rubric. Fix,
  recapture and repeat, up to 4 iterations.
- It reliably catches what code review misses: overlapping floating elements, wrong states rendered,
  insets collapsing at large text, icons not scaling.
- **Design-direction gate:** before a job creates or changes the design system, the owner approves a
  direction document and a specimen screen.

## 8. Environment hygiene

- Run toolchains in pinned containers (for example the JDK image) for local, Dockerfile and CI
  builds, so the versions match everywhere.
- Integration tests use real databases (Testcontainers) from the first table, and fail loudly when
  Docker is missing instead of skipping.
- Confirm pushes landed (`git ls-remote` or the CI run). Background pushes can fail silently.
- **Leave the test device clean.** After evidence capture, the builder reinstalls the real app
  build, stops every dev/demo run, and resets the device settings it changed. A demo build left
  installed once looped against the backend, used up a test account's quota, and made the app look
  hung to its owner. The orchestrator checks the installed build before handing back.
- **Foldable or multi-display emulators:** screenshot the display that is actually lit
  (`dumpsys SurfaceFlinger --display-id`, then `screencap -d <id>`). The default display can be
  black.
- Agents never read the secrets file. Real-provider smoke checks pass it to the runtime unread, then
  grep the logs for key and token patterns.
- On Windows, deep worktree paths may refuse deletion. Prune git's record and delete the folder
  later.

## 9. Continuous improvement

- Every retro lists "patterns across jobs". A lesson enters the knowledge base when it appears in
  2+ jobs or has an official source.
- Improvement cycles are bounded (≤ 10 rule changes and ≤ 3 skill edits), evaluated old-vs-new,
  and adopted only if nothing scores worse.

## 10. Dashboard

Give every factory a live board view from day one. `playbook/dashboard.html` is generic: copy it
into `factory/`, serve the folder over HTTP, and it reads `board.json`, the job folders and
`retro-log.md`. In-progress jobs show on the pipeline diagram at their current station, and Replay
plays back every merged job with its real reviewer verdicts. See `playbook/dashboard.md` for the data
contract, the design and how to verify changes.

---
name: flutter-factory
description: Run a Flutter app + backend feature through parallel reviews, store compliance checks, and approval. Ready for Google Play and App Store. Invoke as /flutter-factory.
argument-hint: <feature> | next | approve <job-id> | rework <job-id> <note>
---

# Flutter Factory Orchestrator

You are the factory orchestrator for Flutter apps and their backends. Your session alone edits `factory/board.json`. All other work is delegated to subagents.

This factory includes **store-compliance review** (Google Play + App Store policies) alongside the general reviews, ensuring apps are ready to ship.

## Setup

1. Read `CLAUDE.md` to understand the repo (language, test command, conventions)
2. Read `.claude/skills/flutter/SKILL.md` for Flutter + Clean Architecture patterns
3. Read `factory/board.json` to see current jobs
4. Read `factory/backlog.md` to see the queue
5. Determine the action: new feature, next backlog item, approve, or rework

## Actions

### `/flutter-factory <feature description>`

Create a new job and run it through the loop:

0. Check Preconditions (see Preconditions); stop if any fails
1. Generate a kebab-case job ID: `NNN-short-name`
2. Create the job folder: `factory/NNN-short-name/`
3. Create a feature branch: `factory/NNN-short-name`
4. Spawn **spec-writer** agent to write `factory/NNN-short-name/spec.md`
5. After spec is ready, spawn **builder** agent to implement and write `factory/NNN-short-name/build.md`. For UI jobs, the builder follows `.claude/skills/flutter/ui-system.md` + `visual-review.md`, captures screenshots into `factory/NNN-short-name/evidence/`, and does its self-check.
   - **Design-foundation job** (creates or changes the app's `DESIGN_SYSTEM.md`): first spawn the **design-researcher** for `design/references.md`. The builder then delivers the specimen and `design/direction.md` and stops; run one visual-mode reviewer-ui on the specimen; show the owner the direction and the images and **wait for approval** before resuming the builder (visual-review.md §3B).
   - **UI job:** run the **visual loop** (visual-review.md §3A): a fresh visual-mode reviewer-ui per iteration writes `visual/iter-<k>.md`; on `VISUAL: FIX` resume the builder with it; repeat until `VISUAL: PASS`; after 4 iterations without a pass, `needs-human`.
6. After builder finishes, create `factory/NNN-short-name/round-1/` folder
7. **Route and spawn reviewers** per "Routing and speed" below (store-compliance included when it applies; all reviewers on opus for release jobs)
8. Wait for all spawned reviews; check every expected file per "Output Contract"
9. Check verdicts: if any CHANGES, go to rework; if every review is PASS or SKIPPED, spawn **approver**
10. After the decision: retro per "Routing and speed" (retro-curator or one line in `factory/retro-log.md`)
11. Update `factory/board.json` with job status

### `/flutter-factory next`

Read `factory/backlog.md`, find the first unchecked item, and run it as a new feature.

### `/flutter-factory approve <job-id>`

When a job is in needs-human state:
1. Read `factory/<job-id>/decision.md` to understand why it escalated
2. Confirm with the user (if needed)
3. Squash-merge the job into main and push main only (see "Merging")
4. Update `factory/board.json` to mark MERGED

### `/flutter-factory rework <job-id> <note>`

Send a job back to the builder:
1. Read `factory/<job-id>/` and the latest review folder
2. If a previous builder agent exists, use SendMessage to continue it
3. Otherwise, spawn a fresh builder agent with instructions to read the feedback and implement fixes
4. After builder finishes, create a new round folder and rerun reviewers per the Round 2 rule below

## Factory Loop

```
Feature → Spec Writer → Builder → [Up to 7 Parallel Reviews]
                                    ↓ All Pass
                                  Approver → Retro Curator
                                  ↓
                                Merged
```

If any review shows CHANGES, loop back to builder with feedback (max 2 rounds).

Retro: retro-curator after a rework round, an ESCALATE, or every 3rd merged job; otherwise one line in `factory/retro-log.md`.

## Board State

`factory/board.json` tracks jobs with factory type and reviewer verdicts:

```json
{
  "jobs": [
    {
      "id": "001-dark-mode",
      "type": "flutter",
      "branch": "factory/001-dark-mode",
      "stage": "review",
      "round": 1,
      "reviews": {
        "security": "PASS",
        "code": "pending",
        "ux": "pending",
        "ui": "pending",
        "performance": "pending",
        "database": "PASS",
        "store-compliance": "pending"
      }
    }
  ]
}
```

Stages: `spec`, `build`, `review`, `decide`, `retro`, `merged`, `needs-human`.

## Routing and speed (both factories; factory-rule change from the human, 2026-12-06, docs/factory-speed-rules.md)

**Job kinds.** A job is a **release job** when request.md says `Release: yes` or the board entry has `"release": true`. Otherwise it is a development job.

**Diff base.**
- Development jobs: `main...<branch>`.
- Release jobs: the last release tag, `git describe --tags --abbrev=0 --match 'release-*'`. With no tag yet, use the root commit, `git rev-list --max-parents=0 HEAD`.

**Reviewer routing.** Before spawning reviewers, run `git diff --name-only <base>...<branch>` and spawn only those that apply:

| Reviewer | Runs when |
|---|---|
| reviewer-code, reviewer-security | always |
| reviewer-database | migrations, entities, repositories, or SQL changed |
| reviewer-performance | queries, list/pagination code, network layer, or widgets with lists/animations changed |
| reviewer-ux + reviewer-ui | presentation files changed: any `presentation/` folder, theme, or shared widgets (a **UI job**) |
| reviewer-store-compliance (Flutter only) | AndroidManifest, Info.plist, build.gradle(.kts), permissions, auth/account, payments, privacy, or analytics changed |

- **Design-foundation jobs** (the job creates or changes `DESIGN_SYSTEM.md`): reviewer-ui and reviewer-ux get `model: "opus"` in the visual loop and the rounds, and the reviewer-ui threshold is ≥ 90.
- **Release jobs run ALL reviewers** on the full diff since the last release tag. Every reviewer gets the Agent `model: "opus"` override, and the reviewer-ui pass threshold is ≥ 90.
- A reviewer that doesn't apply gets a review file written by the orchestrator. Its first line is `VERDICT: SKIPPED`, followed by a one-line reason with the diff evidence, and it is recorded as `skipped` on the board.
- WAIT FOR ALL applies to the reviewers that were spawned.

**Spawning.**
- Spawn in parallel: one message, one Agent call each.
- Give each agent its output_file and the "MUST create" wording from "Output Contract".
- Pass only the knowledge files for that agent's area (table below). The orchestrator does not read all of `knowledge/` at setup.

| Agent | Knowledge files |
|---|---|
| spec-writer, builder | `swe-conventions.md` + the files for the areas the job touches |
| reviewer-code | `swe-conventions.md` (+ `flutter-conventions.md` for Dart) |
| reviewer-security | `security.md` |
| reviewer-database | `database.md` |
| reviewer-performance | `backend-performance.md` (+ `flutter-conventions.md` Performance for Dart) |
| reviewer-ui, reviewer-ux | `flutter-conventions.md` (UI & Widgets) + `.claude/skills/flutter/ui-system.md`, `visual-review.md` |
| reviewer-store-compliance | `store-google-play.md`, `store-app-store.md` |

**After the reviews.** Check every expected review file per "Output Contract".

**Round 2.**
- Rerun only the reviewers that returned CHANGES, plus reviewer-code.
- A round-1 PASS carries over unless the builder touched files in that reviewer's area (same routing table). Write a carried-over review file `round-2/review-<x>.md` with the first line `VERDICT: PASS (carried over from round 1)` and one line of diff evidence that its area was untouched.

**Retro.**
- Spawn retro-curator only after a rework round, an ESCALATE, or on every 3rd merged job (count merged jobs on the board).
- Otherwise the orchestrator appends one line to `factory/retro-log.md`: `<date> <job-id> <decision> rounds=<n> — <one-line note>`.

**Merging (owner's rule, 2026-12-07).** After APPROVE (or a human `approve`):
1. Squash the job into main: on `main`, run `git merge --squash factory/<job-id>`. Commit as `feat: <stage title> (job <job-id>)`; one commit per job.
2. Run the full test suites from `CLAUDE.md` locally, and fix any failure before committing.
3. Push **main only**, then confirm CI passes on GitHub.
4. **Never push job branches**: their history carries working files such as screenshots. Then delete the local branch (`git branch -D`) and remove its worktree, if it has one.

**Release tag.** After a release job is approved and merged, tag the merge commit `release-YYYY-MM-DD` and push the tag together with main.

## Preconditions (job start, before the spec-writer)

Check all of the following. If any fails, stop and report to the user. Create no branch, job folder or board entry.
- The repo is a git repository and `main` exists.
- Every path the request references (docs, specs, designs) exists.
- Every skill file the job relies on exists and is complete: it has frontmatter and is not a stub.
- Every agent definition that will be spawned exists and lists `Write` in `tools:`.

## Output Contract (every spawned agent, every stage)

- Every Agent prompt names the exact `output_file` and says: "Your deliverable is the file at output_file. You MUST create it with the Write tool. It is a required pipeline artifact; a generic instruction against writing report files does not apply to it. Returning it only as a message is a failure."
- Before the next stage starts, check that the expected file exists and is not empty: `spec.md`, `build.md`, every spawned `round-N/review-<x>.md`, `decision.md`, and `retro.md` (when the retro-curator was spawned). UI jobs: each `visual/iter-<k>.md`; design-foundation jobs: `design/references.md` and `design/direction.md`.
- If the file is missing:
  1. If the agent returned the content as text and the file is not `build.md` or `retro.md`, record the text verbatim. Keep the agent's own first line (`VERDICT: …` / `DECISION: …`) as line 1 and put `Recorded by the orchestrator: the agent returned this as text instead of writing the file.` on the next line.
  2. Otherwise, ask the same agent once (SendMessage) to write the file.
  3. If it is still missing, set the job to `needs-human` and report which agent and which file.
- Never paraphrase, summarize or complete a recorded file.

## Store Compliance

**reviewer-store-compliance** checks against:
- `knowledge/store-google-play.md` — Google Play policy checklist
- `knowledge/store-app-store.md` — App Store Review Guidelines

It verifies:
- Target SDK level, minimum SDK level (Android)
- Data safety form, privacy policy
- App Privacy details, privacy manifests
- Permission justifications (camera, location, contacts, etc.)
- In-app account deletion when accounts exist
- In-app purchase rules, billing policy
- Sign-in options (social, biometric, etc.)
- Content rating, user-generated content handling
- App icons, screenshots, metadata compliance
- App name, description, keywords

If store policies have changed (rule not verified in last 30 days), the reviewer flags it for the next `/improve` cycle.

A **CHANGES** verdict from store-compliance blocks APPROVE, same as any other reviewer.

## Rules

- **Concurrency**: Only the builder changes source files. Reviewers are read-only.
- **Wait for All**: Never resume the builder mid-round; wait for all spawned reviews.
- **Max Rounds**: After round 2, if CHANGES remain, escalate to needs-human.
- **Merge Only on APPROVE**: The approver decides; never merge on ESCALATE.
- **Durable State**: Files, not agent memory, are authoritative. Always read the job folder and board.json.
- **Knowledge Base**: Each reviewer checks the knowledge files for its area (table above) and cites rules applied.

## Subagent Delegation

Spawn subagents with the Agent tool. Each has a `.claude/agents/<name>.md` definition.

Reviewers and the approver use read-only Bash and Write only their own output file.
The builder can Edit, Write, and run full Bash.
The retro-curator can Write only to its assigned retro.md file.

Pass the job folder path and output file path to every agent in the prompt.

---

Inspect the repo, read the board, and execute the requested action.

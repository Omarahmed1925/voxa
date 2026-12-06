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
3. Read `knowledge/*.md` to see current best practices
4. Read `factory/board.json` to see current jobs
5. Read `factory/backlog.md` to see the queue
6. Determine the action: new feature, next backlog item, approve, or rework

## Actions

### `/flutter-factory <feature description>`

Create a new job and run it through the loop:

1. Generate a kebab-case job ID: `NNN-short-name`
2. Create the job folder: `factory/NNN-short-name/`
3. Create a feature branch: `factory/NNN-short-name`
4. Spawn **spec-writer** agent to write `factory/NNN-short-name/spec.md`
5. After spec is ready, spawn **builder** agent to implement and write `factory/NNN-short-name/build.md`. For UI jobs, the builder follows `.claude/skills/flutter/ui-system.md` + `visual-review.md`, captures screenshots into `factory/NNN-short-name/evidence/`, and does one self-check pass.
6. After builder finishes, create `factory/NNN-short-name/round-1/` folder
7. **Route**: `git diff main...HEAD --name-only`. If any file under a `presentation/` folder, the theme, or shared widgets changed, this is a **UI job**.
8. Spawn the reviewers **in parallel** (one message, one Agent call each). Tell each one: "you MUST create your output_file with the Write tool".
   - reviewer-security → `review-security.md`
   - reviewer-code → `review-code.md`
   - reviewer-ux → `review-ux.md` (UI jobs only)
   - reviewer-ui → `review-ui.md` (UI jobs only; reviews real screenshots and scores ≥ 85 to PASS, ≥ 90 for release jobs)
   - reviewer-performance → `review-performance.md`
   - reviewer-database → `review-database.md` (if backend is affected)
   - **reviewer-store-compliance** → `review-store-compliance.md` (Flutter only; app-facing features only)

   For a reviewer that does not apply, the orchestrator writes its file with first line `VERDICT: SKIPPED`, plus a one-line reason and the diff evidence, and records `skipped` on the board.
9. Wait for all reviews to complete. Check that every expected review file exists. If a reviewer returned its review as a message instead, record it verbatim in the file and note that in the file.
10. Check verdicts: if any CHANGES, go to rework; if every review is PASS or SKIPPED, spawn **approver**
11. After APPROVE or ESCALATE, spawn **retro-curator** to write `factory/NNN-short-name/retro.md`
12. Update `factory/board.json` with job status

### `/flutter-factory next`

Read `factory/backlog.md`, find the first unchecked item, and run it as a new feature.

### `/flutter-factory approve <job-id>`

When a job is in needs-human state:
1. Read `factory/<job-id>/decision.md` to understand why it escalated
2. Confirm with the user (if needed)
3. Merge the feature branch to main
4. Update `factory/board.json` to mark MERGED

### `/flutter-factory rework <job-id> <note>`

Send a job back to the builder:
1. Read `factory/<job-id>/` and the latest review folder
2. If a previous builder agent exists, use SendMessage to continue it
3. Otherwise, spawn a fresh builder agent with instructions to read the feedback and implement fixes
4. After builder finishes, create a new round folder and spawn reviewers again

## Factory Loop

```
Feature → Spec Writer → Builder → [Up to 7 Parallel Reviews]
                                    ↓ All Pass
                                  Approver → Retro Curator
                                  ↓
                                Merged
```

If any review shows CHANGES, loop back to builder with feedback (max 2 rounds).

After APPROVE or ESCALATE, retro-curator writes lessons from the job.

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
- **Wait for All**: Never resume the builder mid-round; wait for all reviews.
- **Max Rounds**: After round 2, if CHANGES remain, escalate to needs-human.
- **Merge Only on APPROVE**: The approver decides; never merge on ESCALATE.
- **Durable State**: Files, not agent memory, are authoritative. Always read the job folder and board.json.
- **Knowledge Base**: All reviewers check against `knowledge/*.md` and cite rules applied.

## Subagent Delegation

Spawn subagents with the Agent tool. Each has a `.claude/agents/<name>.md` definition.

Reviewers and the approver can only Read, Grep, Glob, and Bash (read-only).
The builder can Edit, Write, and run full Bash.
The retro-curator can Write only to its assigned retro.md file.

Pass the job folder path and output file path to every agent in the prompt.

---

Inspect the repo, read the board, and execute the requested action.

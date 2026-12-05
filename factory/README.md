# Software Factory

A Claude Code skill-driven feature factory with parallel reviews, automated checks, and durable state.

## Quick Start

### View the Dashboard

```bash
cd factory
python3 -m http.server
# Open http://localhost:8000/dashboard.html
```

The dashboard polls `board.json` every 2 seconds and displays jobs moving through the pipeline.

### Run a Feature

In any Claude Code session:

```
/factory Add dark mode support
```

The orchestrator will:
1. Create a new job folder: `factory/001-dark-mode/`
2. Create a feature branch: `factory/001-dark-mode`
3. Spawn the spec-writer agent → writes spec.md
4. Spawn the builder agent → implements and writes build.md
5. Spawn 4 reviewers in parallel → security, UX, UI, code
6. If all pass → spawn approver → merge to main
7. If any CHANGES → loop back to builder (max 2 rounds)

### Process an Item from Backlog

```
/factory next
```

Processes the first unchecked item in `factory/backlog.md`.

### Approve a Needs-Human Job

```
/factory approve 001-dark-mode
```

Merges the job to main after human review.

### Send a Job Back for Rework

```
/factory rework 001-dark-mode Better error handling needed
```

Re-runs the builder with feedback and starts a new review round.

## File Structure

```
factory/
  board.json          # Durable state (jobs, stages, verdicts)
  dashboard.html      # Visual board (polls board.json)
  backlog.md          # Queue of features
  README.md           # This file
  
  001-dark-mode/      # One job folder per feature
    spec.md           # Feature specification
    build.md          # Implementation notes
    round-1/          # Review round 1
      review-security.md
      review-ux.md
      review-ui.md
      review-code.md
    round-2/          # Review round 2 (optional, if needed)
      review-security.md
      review-ux.md
      review-ui.md
      review-code.md
    decision.md       # Final approval decision
```

## Stages

- **Spec** — spec-writer creates the feature specification
- **Build** — builder implements the feature and tests it
- **Review** — 4 reviewers audit in parallel (security, UX, UI, code)
- **Decide** — approver makes final decision (APPROVE or ESCALATE)
- **Merged** — job merged to main
- **Needs-Human** — decision escalated; waiting for `/factory approve`

## Review Verdicts

- **PASS** — no issues found
- **CHANGES** — issues that must be fixed (triggers rework loop)
- **pending** — review not yet complete

## Decision Verdicts

- **APPROVE** — all checks pass, ready to merge
- **ESCALATE** — something needs human attention before merge

## Backlog Format

Add items to `factory/backlog.md` as a checkbox list:

```md
- [ ] Add dark mode toggle
- [ ] Implement rate limiting on API endpoints
- [ ] Add user authentication via OAuth
```

The `/factory next` command checks the first unchecked item, moves it through the factory, then marks it as complete.

## Rules

- Only the **main Claude Code session** (orchestrator) edits `board.json`
- Each **subagent** writes only its assigned output file
- **Reviewers** are read-only; only the builder edits source code
- **Max 2 rounds**: after round 2, unresolved issues escalate to needs-human
- **Wait for all**: never resume the builder while reviews are pending
- **Files are authoritative**: agents read the job folder, not conversation memory

## Customization

### Edit the Factory Loop

Modify `.claude/skills/factory/SKILL.md` to change the orchestration logic.

### Add or Remove Reviewers

Edit the skill, add/remove reviewer agents in `.claude/agents/`, and update `board.json` schema.

### Change Tech Stack

Update `CLAUDE.md` to reflect your language, test command, and conventions. Agents read this file at startup.

### Configure Permissions

Edit `.claude/settings.json` to allow/restrict permissions (git, file writes, etc.).

## Example: Dark Mode Feature

1. Run `/factory Add dark mode toggle`
2. Spec-writer creates `factory/001-dark-mode/spec.md` with:
   - User story
   - 3 acceptance criteria
   - Testing strategy
3. Builder implements:
   - Theme toggle component
   - LocalStorage persistence
   - Tests for each criterion
4. 4 reviewers audit in parallel:
   - Security: "✓ no localStorage risks, properly sanitized"
   - UX: "✓ toggle discoverable, feedback immediate"
   - UI: "✓ consistent with design system, responsive"
   - Code: "✓ well-tested, no TypeScript errors"
5. All PASS → Approver decides APPROVE
6. Merged to main ✓

## Troubleshooting

### A job is stuck in "pending review"

Check that all 4 reviewers have written their files to `factory/<job-id>/round-N/`.

### Builder can't see feedback

Ensure the builder reads the latest `factory/<job-id>/round-N/` folder with review verdicts.

### Dashboard shows no jobs

Verify `factory/board.json` exists and contains jobs with correct `stage` values.

### Approver won't merge

Check `factory/<job-id>/decision.md` to see if the decision was ESCALATE. Use `/factory approve <job-id>` after human review.

## Tips

- Keep specs concise—reviewers should understand the goal in 2 minutes
- Acceptance criteria should be testable: "when X, then Y" format
- Dashboard is read-only; use Claude Code commands to advance jobs
- Use `/factory rework` early if feedback is clear; don't wait for ESCALATE
- Monitor the dashboard during batch runs to catch blocking issues

---

*Built with Claude Code + Superpowers* 🏭

# Voxa Project Guide

This project uses a learning software factory for feature development. It runs two parallel factories (general and Flutter), learns from finished jobs, and auto-improves its skills and knowledge base.

## Quick Start

### General Software
```
/factory <feature description>          start a job
/factory next                            process backlog
/factory approve <job-id>                merge after review
/factory rework <job-id> <note>         send back for fixes
```

### Flutter Apps (with store compliance)
```
/flutter-factory <feature>              start a Flutter job
/flutter-factory next                    process Flutter backlog
/flutter-factory approve|rework ...     (same as general)
```

### Self-Improvement
```
/improve auto                            auto-directed research cycle
/improve <topic>                         focused research (e.g., "flutter performance")
/improve approve <cycle-id>              adopt an improvement after review
/improve status                          knowledge freshness report
```

## Factories

**Both factories include:**
- 6 parallel reviewers (security, code, UX, UI, performance, database)
- Knowledge-based reviews citing best practices from `knowledge/*.md`
- Max 2 rework rounds; escalate to needs-human if issues remain

**Flutter factory adds:**
- Store compliance reviewer (Google Play + App Store policies)
- Retro curator (learns from each finished job)

## Tech Stack

- **Language**: Node.js / TypeScript (assume npm for testing)
- **Test command**: `npm test`
- **Conventions**: ESM modules, strict TypeScript, unit + integration tests

## Knowledge Base

Located in `knowledge/`:
- `swe-conventions.md` — general software best practices
- `backend-performance.md` — server optimization
- `database.md` — schema, queries, transactions, backups
- `security.md` — auth, injection prevention, secrets, privacy
- `flutter-conventions.md` — MVVM, Clean Architecture for Flutter (see `.claude/skills/flutter/SKILL.md` for full reference)
- `store-google-play.md` — Google Play policy checklist
- `store-app-store.md` — App Store Review Guidelines
- `CHANGELOG.md` — history of improvements

Each rule is sourced, dated, scoped, and updated by the improvement loop.

## Improvement Cycle

1. **Research** (5 parallel researchers) → `research/*.md`
2. **Curate** (deduplicate, generalize) → `proposal.md`
3. **Edit** (apply to skills/knowledge) → `diff.md` on improve branch
4. **Evaluate** (run eval suite, compare old vs new) → `eval.md`
5. **Approve** (adopt if eval passes) → merge to main + CHANGELOG entry

Cycles run on demand (`/improve auto`, `/improve <topic>`) or when rules are outdated (>90 days) or issues recur (2+ jobs).

## Factory Rules (Protected)

Never weaken without human approval:
- **WAIT FOR ALL**: never resume builder mid-round
- **Max 2 rounds**: escalate unresolved to needs-human
- **Never merge on ESCALATE**: only APPROVE merges
- **Only orchestrator writes board.json**
- **Only builder edits source code**
- **Store-compliance blocks APPROVE** (Flutter only)

## Dashboard

Open `factory/dashboard.html` in browser to visualize:
- Jobs moving through stages (spec → build → review → decide → retro → merged)
- Reviewer verdicts (PASS/CHANGES/pending)
- Improvement cycles (research → curate → edit → eval → decision)
- Knowledge freshness (rules verified in last 90 days vs older)

Dashboard polls `factory/board.json` every 2 seconds.

---

See `.claude/skills/factory/SKILL.md`, `.claude/skills/flutter-factory/SKILL.md`, `.claude/skills/improve/SKILL.md`, and `.claude/agents/` for implementation details.

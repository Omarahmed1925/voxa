# Extended Software Factory with Self-Improvement

**Version 2.0 — Learning Factory with Flutter Support**

---

## What Changed

The factory has evolved from a simple feature pipeline into a **learning system** that:

1. **Runs two factories in parallel**:
   - `/factory` — General software (any language, backend, CLI)
   - `/flutter-factory` — Flutter apps with store compliance checks

2. **Learns from every job**:
   - Retro curator captures lessons from each finished job
   - Improvement cycle mines retros to find patterns

3. **Improves itself**:
   - Researchers investigate best practices from official sources
   - Curator generalizes findings into universal rules
   - Evaluator verifies improvements don't break existing behavior
   - Approver decides to adopt or reject

4. **Maintains a knowledge base**:
   - 7 knowledge files with 100+ best-practice rules
   - Every rule is sourced, dated, scoped
   - Rules older than 90 days are flagged for re-verification
   - CHANGELOG tracks all changes

---

## New Files & Folders

### Skills (Orchestrators)
- `.claude/skills/factory/SKILL.md` — refactored for general software
- `.claude/skills/flutter-factory/SKILL.md` — **NEW** Flutter factory
- `.claude/skills/flutter/SKILL.md` — **NEW** (moved from flutterSkill.md)
- `.claude/skills/improve/SKILL.md` — **NEW** self-improvement loop

### Agents (Specialized Workers)
**New reviewers:**
- `.claude/agents/reviewer-performance.md` — app startup, jank, latency, pagination
- `.claude/agents/reviewer-database.md` — schema, indexes, queries, transactions
- `.claude/agents/reviewer-store-compliance.md` — Google Play + App Store policies (Flutter only)

**New improve-loop agents:**
- `.claude/agents/researcher.md` — investigate best practices
- `.claude/agents/curator.md` — deduplicate and generalize findings
- `.claude/agents/skill-editor.md` — apply changes to skills and knowledge
- `.claude/agents/evaluator.md` — run eval suite to verify improvements
- `.claude/agents/retro-curator.md` — write job retrospectives

### Knowledge Base (100+ Rules)
- `knowledge/swe-conventions.md` — architecture, naming, testing, git, API, docs
- `knowledge/backend-performance.md` — HTTP caching, pagination, N+1, async
- `knowledge/database.md` — schema, indexes, migrations, transactions, privacy
- `knowledge/security.md` — auth, injection, secrets, HTTPS, data privacy
- `knowledge/flutter-conventions.md` — MVVM, Clean Architecture, performance
- `knowledge/store-google-play.md` — Android/Google Play compliance (20 rules)
- `knowledge/store-app-store.md` — iOS/App Store compliance (20 rules)
- `knowledge/CHANGELOG.md` — history of all improvements

### Evaluation System
- `evals/rubric.md` — scoring criteria (Correctness, Performance, Security, Code Quality, Compliance)
- `evals/tasks/` — benchmark features (auth, paginated-list, offline-cache, file-upload, settings-api, db-query)

### Dashboard Enhancement
- `factory/dashboard.html` — now shows Improvements lane, Knowledge freshness, Store-compliance chips

---

## How the Learning System Works

### 1. Regular Jobs (Both Factories)

**General software** (`/factory Add authentication`)
- Spec-writer → Builder → 6 Reviewers (security, code, UX, UI, perf, db) → Approver → Merged

**Flutter** (`/flutter-factory Add dark mode`)
- Same as general, but adds Store-compliance reviewer (before approver)
- After job completes → Retro-curator writes lessons learned

### 2. The Improvement Cycle (`/improve`)

Runs in phases:

**Phase 1: Research (5 parallel researchers)**
- swe-research: Best practices for software architecture, testing, etc.
- flutter-research: Flutter-specific patterns
- perf-db-research: Backend performance, database optimization
- stores-research: Latest Google Play and App Store policies
- retros-miner: Patterns from past job retrospectives

Each writes `research/<topic>.md` with findings from official sources.

**Phase 2: Curation**
- Curator reads all research
- Deduplicates: "if two researchers mentioned the same thing, merge"
- Generalizes: "remove app-specific details; phrase as universal rules"
- Applies generalization test: "is this rule sourced? Is it phrased generally? Have 2+ jobs cited this issue?"
- Max 10 rules + 3 edits per cycle (prevents scope creep)
- Drops proposals that fail tests

Output: `proposal.md` with proposed additions/changes.

**Phase 3: Implementation**
- Skill-editor reads proposal
- Edits knowledge files, skills, agents (if needed)
- Creates `diff.md` documenting exact changes
- Commits to improve branch (`improve/<date>-<slug>`)

**Phase 4: Evaluation**
- Evaluator runs benchmark suite (`evals/tasks/`) against:
  - Old factory (main branch baseline)
  - New factory (improve branch with changes)
- Scores both using rubric (Correctness, Performance, Security, Code Quality, Compliance)
- **Adoption criteria**: New ≥ old on all tasks, > old on at least one, all tests pass
- Writes `eval.md` with before/after scores

**Phase 5: Approval**
- Approver reviews evaluation results
- **Decision**: ADOPT (merge), REJECT (discard), ESCALATE (needs human)
- If ADOPT: merge to main, add entry to `knowledge/CHANGELOG.md`, mark in board.json
- If REJECT: discard, note why in proposal.md
- If ESCALATE: mark needs-human, explain in decision.md

### 3. When Improvement Cycles Run

**Automatic (`/improve auto`)**
- Rules older than 90 days (need re-verification)
- Rules flagged as outdated by reviewers (e.g., "store policy changed")
- Patterns from 2+ job retros (e.g., "auth bugs in 3 jobs → add auth best-practice rule")

**Manual (`/improve <topic>`)**
- User runs `/improve flutter performance` → researchers focus on that topic
- User runs `/improve postgres indexing` → database researcher investigates

---

## Protected Rules (Immutable)

The improve loop can never weaken these without human ESCALATE:

1. **WAIT FOR ALL**: Never resume builder while reviews are pending
2. **Max 2 rounds**: Unresolved issues escalate to needs-human
3. **Never merge on ESCALATE**: Only APPROVE triggers merge to main
4. **Only orchestrator writes board.json**: No subagent modifies it
5. **Only builder edits source code**: Reviewers are read-only
6. **Store-compliance blocks APPROVE** (Flutter only): All reviewers including store must PASS
7. **This Rules section itself**: Never modified without human approval

Attempting to weaken any of these triggers automatic ESCALATE + human review.

---

## Commands Cheat Sheet

```bash
# General software factory
/factory <feature>                      # Start a job
/factory next                           # Next backlog item
/factory approve <id>                   # Merge after human review
/factory rework <id> <note>             # Send back for fixes

# Flutter factory (includes store compliance)
/flutter-factory <feature>              # Start Flutter job
/flutter-factory next                   # Next Flutter backlog item
/flutter-factory approve|rework ...     # Same as general

# Improvement loop (learns and auto-upgrades)
/improve auto                           # Auto-directed cycle (rules 90+ days old, etc.)
/improve <topic>                        # Focused cycle (e.g., "flutter performance")
/improve approve <cycle-id>             # Adopt an escalated improvement
/improve status                         # Show knowledge freshness, recent cycles

# View
factory/dashboard.html                  # Open in browser for visual board
```

---

## Architecture Diagram

```
┌─────────────────────────────────────────────────────────┐
│          Two Parallel Factories + Knowledge Base          │
└─────────────────────────────────────────────────────────┘
                    ↓                        ↓
            /factory general         /flutter-factory
                    │                        │
         ┌──────────┴──────────┐    ┌────────┴────────┐
         ▼                     ▼    ▼                 ▼
    Spec-Writer           Spec-Writer          Spec-Writer
         │                     │                      │
    Builder ◄──┐           Builder ◄──┐           Builder ◄──┐
         │     │               │       │               │      │
    6 Reviewers  REWORK     6 Reviewers REWORK   7 Reviewers REWORK
    (security,   Loop       (same +      Loop    (+ store-   Loop
     code, ux,   (max 2)    store-comp)  (max 2)  compliance)
     ui, perf,            
     db)       
         │                     │                      │
    Approver               Approver              Retro-Curator
         │                     │                      │
    PASS→Merged           PASS→Merged            Lessons Learned
    ESCALATE              ESCALATE               ↓
    →needs-human          →needs-human       Knowledge Base
         ▲                     ▲                      │
         │                     │                      │
         └─────────────────────┴──────────────────────┘
                              ↑
                   ┌──────────────────────┐
                   │  Improvement Cycle   │
                   │    /improve auto     │
                   │  /improve <topic>    │
                   │                      │
                   │ 1. Researchers       │
                   │ 2. Curator           │
                   │ 3. Skill-Editor      │
                   │ 4. Evaluator         │
                   │ 5. Approver          │
                   │                      │
                   │ Output: Updated      │
                   │ knowledge/*.md       │
                   │ .claude/skills/*.md  │
                   │ .claude/agents/*.md  │
                   └──────────────────────┘
```

---

## Example: First Improvement Cycle

**Trigger**: `/improve auto` after 2-3 jobs have completed

**Research Phase**:
- swe-researcher reads Dart/Flutter docs, Clean Architecture books
- perf-researcher reads PostgreSQL docs, Redis docs, HTTP RFC
- stores-researcher checks latest Google Play and App Store guidelines
- retros-miner finds "N+1 query" mentioned in 3 job retros

**Curation Phase**:
- Finds overlapping findings: "paginate all list endpoints" appears in 2 researchers + retros
- Generalizes: "Every API endpoint returning multiple items must support pagination"
- Drops: "Use WebP for images" (appeared in only 1 researcher; needs 2+ sources or retros)
- Approves: 8 new rules

**Implementation Phase**:
- skill-editor adds 8 rules to `knowledge/backend-performance.md`, `knowledge/database.md`, etc.
- Commits to `improve/2026-12-05-first-cycle` branch

**Evaluation Phase**:
- evaluator runs 6 benchmark tasks (auth, paginated-list, etc.)
- Old factory: average 7.9/10
- New factory: average 8.8/10
- All tests pass ✓

**Approval Phase**:
- Approver reviews eval results
- Decision: **ADOPT** (improves all tasks, no regressions)
- Merges to main
- Adds to `knowledge/CHANGELOG.md`
- Board marks cycle as MERGED

**Result**: Knowledge base now guides all future jobs with these 8 new rules. Next 10 jobs benefiting from them.

---

## Why This Works

1. **Generalizes from real experience**: Improvements come from actual job failures, not theory.
2. **Verifies before adopting**: Eval suite prevents regressions.
3. **Respects protected rules**: Can't break the core factory (WAIT FOR ALL, max rounds, etc.).
4. **Self-documenting**: Every rule has source URL + verification date; no tribal knowledge.
5. **Scales with time**: As more jobs run, more patterns emerge; more improvements proposed.
6. **Transparent**: CHANGELOG tracks every change. Easy to revert if an improvement breaks things.

---

## First Steps

1. **Review the structure**:
   - Read `CLAUDE.md` for overview
   - Open `factory/dashboard.html` to see the visual board
   - Skim `knowledge/*.md` to see existing rules

2. **Run a test job**:
   - `/factory Add authentication` or `/flutter-factory Add dark mode`
   - Watch the dashboard as it flows through stages

3. **Inspect a finished job**:
   - After a job completes, read `factory/<job-id>/retro.md` to see what was learned
   - Review `factory/<job-id>/round-N/review-*.md` to see reviewer feedback

4. **Run an improvement cycle**:
   - `/improve auto` to let it research best practices
   - Review `factory/improvements/<date>/proposal.md` to see proposed changes
   - Run `/improve approve <cycle-id>` to adopt (if eval passed)

---

## Glossary

- **Job**: One feature/bug/task flowing through the factory
- **Round**: One pass through all reviewers; max 2 rounds per job
- **Board**: `factory/board.json` — durable state tracking all jobs
- **Retro**: `factory/<job-id>/retro.md` — lessons learned from one job
- **Cycle**: One improvement loop (research → curate → edit → eval → approve)
- **Knowledge**: `knowledge/*.md` — the evolving best-practices guide
- **Protected rule**: A rule the improve loop can never weaken without human ESCALATE

---

**Built for learning and growth.** The factory improves every day. 🏭📈

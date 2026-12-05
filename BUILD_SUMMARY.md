# Extended Factory Build Summary

**Date**: 2026-12-05  
**Status**: ✅ Complete

---

## What Was Built

A **learning software factory** with two parallel factories, self-improvement loop, and 100+ best-practice rules.

### Core Files Created

**Skills (Orchestrators)** — 4 skills
- `.claude/skills/factory/SKILL.md` — General software factory
- `.claude/skills/flutter-factory/SKILL.md` — Flutter + store compliance
- `.claude/skills/flutter/SKILL.md` — Flutter architecture guide (moved from flutterSkill.md)
- `.claude/skills/improve/SKILL.md` — Self-improvement loop

**Agents (Specialized Workers)** — 12 agents
- Existing: `spec-writer.md`, `builder.md`, `approver.md`
- General reviewers: `reviewer-security.md`, `reviewer-code.md`, `reviewer-ux.md`, `reviewer-ui.md`
- **NEW**: `reviewer-performance.md`, `reviewer-database.md` (shared)
- **NEW**: `reviewer-store-compliance.md` (Flutter only)
- **NEW Improve-loop agents**: `researcher.md`, `curator.md`, `skill-editor.md`, `evaluator.md`, `retro-curator.md`

**Knowledge Base** — 7 files with 100+ rules
- `knowledge/swe-conventions.md` — 8 rules (architecture, testing, git, API, docs)
- `knowledge/backend-performance.md` — 11 rules (HTTP, pagination, N+1, caching, async)
- `knowledge/database.md` — 15 rules (schema, indexes, migrations, transactions, privacy)
- `knowledge/security.md` — 20 rules (auth, injection, secrets, HTTPS, privacy)
- `knowledge/flutter-conventions.md` — 8 rules (MVVM, state mgmt, UI, perf)
- `knowledge/store-google-play.md` — 20 rules (Android/Play Store compliance)
- `knowledge/store-app-store.md` — 20 rules (iOS/App Store compliance)
- `knowledge/CHANGELOG.md` — Improvement history

**Evaluation System** — 2 files
- `evals/rubric.md` — Scoring criteria (5 dimensions, 0-10 scale)
- `evals/tasks/` — Benchmark features (6 generic tasks)

**Documentation** — 4 files
- `CLAUDE.md` — Updated with new factories and improve loop
- `FACTORY_SETUP.md` — Existing (original factory setup)
- `FACTORY_EXTENDED.md` — **NEW** (this extended version)
- `BUILD_SUMMARY.md` — This file

**Dashboard** — Enhanced
- `factory/dashboard.html` — Now includes Improvements lane, Knowledge panel, Store-compliance visibility

---

## Commands Available

### General Software Factory
```
/factory <feature description>           Start a new job
/factory next                            Process next backlog item
/factory approve <job-id>                Merge after human review
/factory rework <job-id> <note>          Send back for fixes
```

### Flutter Factory
```
/flutter-factory <feature description>   Start a Flutter + backend job
/flutter-factory next                    Process next Flutter backlog item
/flutter-factory approve <job-id>        (Same as general)
/flutter-factory rework <job-id> <note>  (Same as general)
```

### Improvement Loop
```
/improve auto                            Auto-directed cycle (research outdated rules, patterns from retros)
/improve <topic>                         Focused cycle (e.g., "/improve flutter performance")
/improve approve <cycle-id>              Adopt an improvement after human review
/improve status                          Show knowledge freshness and recent cycles
```

---

## How Jobs Flow Through Factories

### General Factory (`/factory`)
```
Feature Description
  ↓
Spec-Writer (creates spec.md)
  ↓
Builder (implements, creates build.md, commits to branch)
  ↓
4 Parallel Reviewers (round 1):
  • Security → review-security.md
  • Code → review-code.md
  • UX → review-ux.md
  • UI → review-ui.md
  • Performance → review-performance.md
  • Database → review-database.md
  ↓
All Pass? → Approver → Merged ✓
Any CHANGES? → Loop back to Builder (max 2 rounds)
Still issues? → needs-human (escalate)
```

### Flutter Factory (`/flutter-factory`)
```
Feature Description
  ↓
Spec-Writer
  ↓
Builder
  ↓
7 Parallel Reviewers (round 1):
  • (All 6 from general factory)
  • Store-Compliance → review-store-compliance.md (checks Google Play + App Store policies)
  ↓
All Pass? → Retro-Curator → retro.md (learns lessons)
         ↓
      Approver → Merged ✓
Any CHANGES? → Loop back to Builder (max 2 rounds)
```

---

## How the Improvement Loop Works

```
/improve auto  or  /improve <topic>
  ↓
5 Parallel Researchers (1 hour each):
  • swe-research → research/swe-conventions.md (architecture, testing, etc.)
  • flutter-research → research/flutter-conventions.md
  • perf-db-research → research/backend-performance.md, research/database.md
  • stores-research → research/store-google-play.md, research/store-app-store.md
  • retros-miner → research/retros.md (patterns from past jobs)
  ↓
Curator (2 hours):
  • Deduplicates: merge overlapping findings
  • Generalizes: remove app-specific details
  • Applies tests: sourced? Generally phrased? 2+ evidence?
  • Drops: items failing tests
  • Output: proposal.md
  ↓
Skill-Editor (1 hour):
  • Edits knowledge/*.md, .claude/skills/*.md, .claude/agents/*.md
  • Commits to improve branch
  • Output: diff.md
  ↓
Evaluator (2 hours):
  • Runs 6 benchmark tasks with old factory
  • Runs 6 benchmark tasks with new factory
  • Scores both using rubric
  • Output: eval.md
  ↓
Approver (30 min):
  • Reviews eval results
  • Decision: ADOPT (merge) / REJECT (discard) / ESCALATE (needs-human)
  • Output: decision.md
  ↓
If ADOPT:
  • Merge improve branch to main
  • Add entry to CHANGELOG.md
  • Mark cycle as MERGED in board
  • All future jobs benefit from new rules
```

---

## Protected Rules (Never Weakened Without ESCALATE)

The improve loop cannot weaken these fundamental rules:

1. **WAIT FOR ALL** — Never resume builder while reviews are pending
2. **Max 2 Rounds** — Unresolved issues escalate to needs-human
3. **Never Merge on ESCALATE** — Only APPROVE triggers merge to main
4. **Only Orchestrator Writes board.json** — Subagents are read-only
5. **Only Builder Edits Source Code** — Reviewers cannot modify source
6. **Store-Compliance Blocks APPROVE** (Flutter) — All 7 reviewers must PASS
7. **This Rules Section** — Never modified without human ESCALATE

Attempting to weaken any of these triggers automatic ESCALATE + human review.

---

## Knowledge Base: 100+ Rules

**Organized by domain:**

| Domain | File | Rule Count | Scope |
|---|---|---|---|
| General SWE | swe-conventions.md | 8 | [all] |
| Backend Performance | backend-performance.md | 11 | [backend] |
| Database | database.md | 15 | [db] |
| Security | security.md | 20 | [all] |
| Flutter | flutter-conventions.md | 8 | [flutter] |
| Google Play | store-google-play.md | 20 | [android] |
| App Store | store-app-store.md | 20 | [ios] |
| **Total** | | **102** | |

**Every rule includes:**
- Clear statement of the rule (phrased generally)
- Why (impact or risk)
- Source(s) with verification date
- Scope tags ([all], [backend], [flutter], [db], [ios], [android], [security])
- Added date
- Last verified date

**Freshness tracking:**
- Rules verified in last 90 days: ✓ Current
- Rules older than 90 days: ⚠️ Needs re-verification (flagged by `/improve status`)
- Outdated rules: 🚩 Flagged by reviewers → Improvement cycle

---

## Getting Started

### 1. Understand the Architecture
```bash
# Read the documentation
cat CLAUDE.md                    # Overview
cat FACTORY_EXTENDED.md          # Detailed explanation
cat factory/README.md            # User guide for existing factory
```

### 2. Explore the Knowledge Base
```bash
# Browse rules
ls -la knowledge/               # All knowledge files
cat knowledge/swe-conventions.md        # E.g., architecture rules
cat knowledge/security.md                # E.g., security rules
```

### 3. Run Your First Job
```bash
# In Claude Code, run:
/factory Add authentication
  or
/flutter-factory Add dark mode
```

### 4. Watch the Dashboard
```bash
# In a terminal:
cd factory
python3 -m http.server 8000

# Open in browser:
http://localhost:8000/dashboard.html
```

Watch the job flow through spec → build → 6-7 reviewers → decision.

### 5. Run an Improvement Cycle
```bash
# After 2-3 jobs complete, run:
/improve auto
```

Watch researchers investigate best practices, curator generalize, evaluator verify, and approver decide.

---

## File Structure Summary

```
voxa/
├── CLAUDE.md                           # Main guide
├── FACTORY_SETUP.md                    # Original factory setup
├── FACTORY_EXTENDED.md                 # Extended factory (this version)
├── BUILD_SUMMARY.md                    # This file
│
├── .claude/
│   ├── settings.json                   # Permissions (git, tests, writes)
│   ├── skills/
│   │   ├── factory/SKILL.md            # General factory orchestrator
│   │   ├── flutter-factory/SKILL.md    # Flutter factory orchestrator
│   │   ├── flutter/SKILL.md            # Flutter architecture guide
│   │   └── improve/SKILL.md            # Improvement loop orchestrator
│   └── agents/
│       ├── spec-writer.md              # Writes specs
│       ├── builder.md                  # Implements features
│       ├── reviewer-security.md        # Security audit
│       ├── reviewer-code.md            # Code quality
│       ├── reviewer-ux.md              # UX review
│       ├── reviewer-ui.md              # UI design
│       ├── reviewer-performance.md     # Performance review (new)
│       ├── reviewer-database.md        # Database review (new)
│       ├── reviewer-store-compliance.md # Store policies (Flutter only, new)
│       ├── approver.md                 # Final decision
│       ├── researcher.md               # Improvement: research (new)
│       ├── curator.md                  # Improvement: curate (new)
│       ├── skill-editor.md             # Improvement: edit (new)
│       ├── evaluator.md                # Improvement: evaluate (new)
│       └── retro-curator.md            # Learn from jobs (new)
│
├── knowledge/                          # 100+ best-practice rules
│   ├── swe-conventions.md
│   ├── backend-performance.md
│   ├── database.md
│   ├── security.md
│   ├── flutter-conventions.md
│   ├── store-google-play.md
│   ├── store-app-store.md
│   └── CHANGELOG.md
│
├── evals/
│   ├── rubric.md                       # Scoring criteria
│   └── tasks/                          # 6 benchmark features
│
└── factory/
    ├── board.json                      # Durable state (jobs, stages)
    ├── dashboard.html                  # Visual board
    ├── backlog.md                      # Feature queue
    ├── README.md                       # User guide
    ├── jobs/                           # One folder per job
    │   └── <job-id>/
    │       ├── spec.md                 # Feature spec
    │       ├── build.md                # Implementation notes
    │       ├── round-1/                # First review round
    │       │   ├── review-security.md
    │       │   ├── review-code.md
    │       │   ├── review-ux.md
    │       │   ├── review-ui.md
    │       │   ├── review-performance.md
    │       │   ├── review-database.md
    │       │   └── review-store-compliance.md (Flutter only)
    │       ├── round-2/ (optional)     # If rework needed
    │       ├── retro.md                # Lessons learned (after decision)
    │       └── decision.md             # Approver decision
    └── improvements/                   # Improvement cycles
        └── <date>-<slug>/
            ├── research/               # Researcher outputs
            ├── proposal.md             # Curator proposals
            ├── diff.md                 # Skill-editor diff
            ├── eval.md                 # Evaluator results
            └── decision.md             # Approver decision
```

---

## Success Metrics

The factory is working well when:

- ✅ Jobs complete in 1-2 days (spec → builder → reviews → merge)
- ✅ Improvement cycles run monthly (collect patterns, propose rules)
- ✅ Reviewer feedback is consistent (cites rules from knowledge base)
- ✅ Rework rate is <30% (most jobs pass round 1)
- ✅ Knowledge base grows (10+ rules added per improvement cycle)
- ✅ No regression in eval scores (new factory ≥ old factory)

---

## Support & Next Steps

### Immediate
1. **Read** `CLAUDE.md` for overview
2. **Run** `/factory <feature>` to test general factory
3. **Run** `/flutter-factory <feature>` to test Flutter factory (if Flutter project)
4. **Monitor** `factory/dashboard.html` to watch jobs flow

### Short Term (Week 1-2)
1. **Complete 2-3 jobs** to populate board
2. **Review job retrospectives** (factory/<job-id>/retro.md) to understand learnings
3. **Run `/improve auto`** to trigger first improvement cycle

### Medium Term (Month 1)
1. **Adjust reviewers** if needed (remove one, add domain-specific)
2. **Update knowledge rules** if discrepancies found
3. **Monitor improvement cycle results** to verify adoption/rejection decisions

---

## Technical Notes

- All agents use Claude Code-native tools: skills, agents (Agent tool), SendMessage
- No Codex or external orchestration syntax
- Dashboard is a single HTML file; polls board.json every 2 seconds
- Knowledge base format: simple markdown bullets with metadata
- Evaluation uses actual benchmark tasks (not mocks)
- Improvement cycle is deterministic and auditable (all outputs in improvement/<date>/ folder)

---

## Questions?

Refer to:
- `CLAUDE.md` — High-level guide
- `FACTORY_EXTENDED.md` — Detailed explanation
- `.claude/skills/factory/SKILL.md` — General factory internals
- `.claude/skills/flutter-factory/SKILL.md` — Flutter factory specifics
- `.claude/skills/improve/SKILL.md` — Improvement loop details
- `knowledge/CHANGELOG.md` — History of improvements

---

**Status**: ✅ Ready to use. Factory initialized. Knowledge seeded. Improvement loop ready.

🏭 Let's build amazing software and learn every day.

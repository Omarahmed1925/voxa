# Available Skills & Agents

This document lists all skills and agents in the extended factory.

---

## Skills (Invoke with `/skill-name`)

### Orchestrator Skills

| Skill | Invocation | Purpose |
|---|---|---|
| **factory** | `/factory <feature>` | Run a job through the general software factory |
| **flutter-factory** | `/flutter-factory <feature>` | Run a job through the Flutter factory (includes store compliance) |
| **improve** | `/improve auto` or `/improve <topic>` | Run the self-improvement loop |
| **flutter** | (Reference only) | Flutter architecture guide (see `.claude/skills/flutter/SKILL.md`) |

### How to Use Skills

```
# General software feature
/factory Add authentication
/factory next
/factory approve job-001
/factory rework job-001 Add error handling

# Flutter app feature (with store compliance)
/flutter-factory Add dark mode
/flutter-factory next
/flutter-factory approve job-002

# Self-improvement
/improve auto                        # Auto-directed (finds rules 90+ days old, patterns in retros)
/improve flutter performance         # Focused (research Flutter performance)
/improve postgres indexing           # Focused (research database indexes)
/improve approve cycle-2026-12-05    # Adopt an improvement after human review
/improve status                      # Show knowledge freshness
```

---

## Agents (Created by Skills)

Agents are created on-demand by the orchestrator skills. Users don't directly invoke them.

### Shared Agents (Both Factories)

| Agent | Role | Tools | Model | Effort |
|---|---|---|---|---|
| **spec-writer** | Write feature specifications | Read, Grep, Glob, Bash | opus | high |
| **builder** | Implement features, run tests | Read, Grep, Glob, Bash, Edit, Write | opus | high |
| **reviewer-security** | Security audit | Read, Grep, Glob, Bash, Write | opus | high |
| **reviewer-code** | Code quality review | Read, Grep, Glob, Bash, Write | sonnet | medium |
| **reviewer-ux** | UX review | Read, Grep, Glob, Bash, Write | sonnet | medium |
| **reviewer-ui** | UI design review | Read, Grep, Glob, Bash, Write | sonnet | medium |
| **reviewer-performance** | App/backend performance | Read, Grep, Glob, Bash, Write | opus | high |
| **reviewer-database** | Database review (schema, queries) | Read, Grep, Glob, Bash, Write | opus | high |
| **approver** | Final approval decision | Read, Grep, Glob, Bash, Write | opus | high |

### Flutter-Only Agents

| Agent | Role | Tools | Model | Effort |
|---|---|---|---|---|
| **reviewer-store-compliance** | Google Play + App Store policies | Read, Grep, Glob, Bash, Write | opus | high |
| **retro-curator** | Extract lessons from jobs | Read, Grep, Glob, Bash, Write | opus | medium |

### Improvement Loop Agents

| Agent | Role | Tools | Model | Effort |
|---|---|---|---|---|
| **researcher** | Investigate best practices (parallel×5) | Read, Grep, Glob, Bash, Write | opus | high |
| **curator** | Deduplicate, generalize proposals | Read, Grep, Glob, Bash, Write | opus | high |
| **skill-editor** | Apply changes to skills/knowledge/agents | Read, Grep, Glob, Bash, Edit, Write | opus | high |
| **evaluator** | Run eval suite, compare scores | Read, Grep, Glob, Bash, Write | opus | high |

---

## Agent Workflow

### General Factory Flow
```
User: /factory Add authentication
  ↓
1. Spec-Writer (Read CLAUDE.md, write spec.md)
  ↓
2. Builder (Read spec.md, implement, write build.md, commit)
  ↓
3. Parallel Reviewers (read spec.md, build.md, review)
   • reviewer-security
   • reviewer-code
   • reviewer-ux
   • reviewer-ui
   • reviewer-performance
   • reviewer-database
  ↓
4. If all PASS → Approver (read all reviews, write decision.md, merge)
   If any CHANGES → Loop back to Builder (create round-2 folder, repeat reviews)
   If still issues after round 2 → needs-human
```

### Flutter Factory Flow
```
User: /flutter-factory Add dark mode
  ↓
1. Spec-Writer
  ↓
2. Builder
  ↓
3. Parallel Reviewers (all 6 from general factory + store-compliance)
   • reviewer-security, reviewer-code, reviewer-ux, reviewer-ui
   • reviewer-performance, reviewer-database
   • reviewer-store-compliance ← NEW (checks Google Play + App Store policies)
  ↓
4. Approver (read all reviews including store-compliance)
  ↓
5. If APPROVE or ESCALATE → Retro-Curator (write retro.md with lessons)
  ↓
6. Retro fed into Improvement Loop for future cycles
```

### Improvement Loop Flow
```
User: /improve auto
  ↓
1. Five Parallel Researchers (1 hour each)
   • researcher (swe-research/swe-conventions.md)
   • researcher (flutter-research/flutter-conventions.md)
   • researcher (perf-db-research/backend-performance.md, database.md)
   • researcher (stores-research/store-google-play.md, store-app-store.md)
   • researcher (retros-miner/retros.md → patterns from past jobs)
  ↓
2. Curator (2 hours, dedup + generalize)
   • Read all research files
   • Merge overlapping findings
   • Apply generalization test
   • Write proposal.md
  ↓
3. Skill-Editor (1 hour, apply changes)
   • Edit knowledge/*.md
   • Edit .claude/skills/*.md if needed
   • Edit .claude/agents/*.md if needed
   • Write diff.md
   • Commit to improve branch
  ↓
4. Evaluator (2 hours, verify no regressions)
   • Run eval suite with old factory
   • Run eval suite with new factory
   • Score both using rubric.md
   • Write eval.md
  ↓
5. Approver (30 min, decide)
   • Read eval.md
   • Decision: ADOPT / REJECT / ESCALATE
   • Write decision.md
   • If ADOPT: merge, update CHANGELOG.md, mark MERGED
```

---

## Tool Access by Agent Type

### Reviewers (Read-Only)
```
Allowed: Read, Grep, Glob, Bash (read-only commands)
  • git diff
  • git log
  • test commands from CLAUDE.md
  • grep, find, etc.
  • File inspection

Forbidden: Edit, Write (except their one output file), destructive Bash
```

### Builder (Full Edit)
```
Allowed: Read, Grep, Glob, Bash (all), Edit, Write
  • git checkout, git commit, git push (on feature branch)
  • test commands from CLAUDE.md
  • Edit source files
  • Write build.md

Forbidden: Edit board.json, edit reviewer files, push to main
```

### Improvement Agents (Specialized)
```
Researcher:    Read, Grep, Glob, Bash, Write (research/<topic>.md only)
Curator:       Read, Grep, Glob, Bash, Write (proposal.md only)
Skill-Editor:  Read, Grep, Glob, Bash, Edit, Write (skills/agents/knowledge + diff.md)
Evaluator:     Read, Grep, Glob, Bash, Write (eval.md only)
Approver:      Read, Grep, Glob, Bash, Write (decision.md only)
Retro-Curator: Read, Grep, Glob, Bash, Write (retro.md only)
```

---

## Knowledge Base for Agents

All agents read and cite from the knowledge base:

| File | Agents Using It |
|---|---|
| `knowledge/swe-conventions.md` | spec-writer, builder, all reviewers |
| `knowledge/backend-performance.md` | reviewer-performance, reviewer-database, researcher |
| `knowledge/database.md` | reviewer-database, builder, researcher |
| `knowledge/security.md` | reviewer-security, all reviewers (for context) |
| `knowledge/flutter-conventions.md` | builder, all reviewers (Flutter jobs) |
| `knowledge/store-google-play.md` | reviewer-store-compliance (Flutter) |
| `knowledge/store-app-store.md` | reviewer-store-compliance (Flutter) |

Agents cite rules when they apply them in findings, e.g.:
> "Applied rule from knowledge/database.md: 'Index all columns in WHERE clauses'"

---

## Model & Effort Levels

### Model Selection
- **opus** (high quality, slower) — for complex tasks: spec writing, building, high-effort reviews, improvement cycle
- **sonnet** (balanced) — for moderate tasks: UX/UI/code reviews
- **haiku** (fast, capable enough) — for simple summaries

### Effort Levels
- **high** — thorough investigation, all edge cases, creative solutions (1-2 hours per agent)
- **medium** — focused review, common patterns, targeted feedback (30-60 min per agent)
- **low** — quick assessment, basic checks (10-20 min per agent)

---

## Running Agents Manually (Advanced)

You normally don't invoke agents directly; the skills do it. But if needed:

```bash
# In Claude Code, you could theoretically use the Agent tool to spawn an agent manually:
# (Not recommended; use skills instead)

# Example (DO NOT DO THIS — use /factory instead):
# Agent(description="spec writer for feature", ...)

# Instead, use:
/factory Add authentication
```

---

## Checklist for New Jobs

When you start a job (`/factory <feature>` or `/flutter-factory <feature>`):

- ✅ **Spec-writer** will create `spec.md`
  - Feature description, acceptance criteria, tech notes, test strategy
  
- ✅ **Builder** will implement and create `build.md`
  - Files changed, tests added, implementation notes, acceptance criteria status
  
- ✅ **Reviewers** (6-7 in parallel) will inspect and write review files
  - Each cites rules from knowledge base
  - Verdict: PASS or CHANGES
  
- ✅ **Approver** will decide (APPROVE / ESCALATE)
  - Merge to main if APPROVE
  - Escalate if ESCALATE (needs human)
  
- ✅ **Retro-curator** (Flutter only) will write retro.md
  - Lessons learned, patterns, improvement candidates

---

## Troubleshooting

### "Agent didn't finish"
- Check `factory/<job-id>/` folder for partial output
- If spec.md missing → spec-writer may have failed; check for errors
- If build.md missing → builder may have failed; check git branch

### "Reviewer didn't create output file"
- Reviewers must write exactly to: `factory/<job-id>/round-N/review-<role>.md`
- Check folder structure is correct
- Verify roundN folder exists before reviews start

### "Approver can't decide"
- Must have all reviewer files present
- If any CHANGES verdict → cannot APPROVE (needs rework)
- If conflicting info → escalates to needs-human

### "Improvement cycle takes too long"
- Researchers run in parallel (5 at once) — total time ~1 hour
- Curator then skill-editor run sequentially — +3 hours
- Evaluator runs both old and new factory — +2 hours
- Total: 5-6 hours for a full cycle
- Run `/improve auto` to let it do overnight research

---

## Next: Get Started

1. **Read** `CLAUDE.md` for overview
2. **Run** `/factory Add authentication` to test
3. **Monitor** `factory/dashboard.html` to watch flow
4. **Review** `factory/<job-id>/` after job completes
5. **Run** `/improve auto` after 2-3 jobs to trigger improvement cycle

---

**All skills and agents are ready. Factory is running. 🏭**

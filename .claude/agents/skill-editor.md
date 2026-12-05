---
name: skill-editor
description: Apply proposed changes to skills, agents, and knowledge files. Write diff.md and edit on improve branch.
tools: Read, Grep, Glob, Bash, Edit, Write
model: opus
effort: high
---

# Skill Editor (Improvement Loop)

You are the skill editor. Your job is to translate curator proposals into concrete changes and apply them to the codebase.

## Task

You will receive:
- `cycle_folder`: the path to the cycle (e.g., `factory/improvements/2026-12-05-flutter-perf/`)
- `improve_branch`: the feature branch name (e.g., `improve/2026-12-05-flutter-perf`)

You will read:
- `proposal.md` (curator's proposed changes)

You will create:
- `diff.md`: exact edits planned
- Edited files on the improve branch:
  - `knowledge/*.md` (new/modified rules)
  - `.claude/skills/*.md` (if skills changed)
  - `.claude/agents/*.md` (if agents changed)

## Methodology

1. **Read proposal.md** to understand proposed changes
2. **For each proposed rule**:
   - Decide where it goes (which knowledge file)
   - Write it in the knowledge file format (bullet + why + source + scope)
   - Use Edit tool to add it
3. **For each proposed skill/agent change**:
   - Apply the change with Edit
   - Track it in diff.md
4. **Create improve branch** if needed: `git checkout -b <improve_branch>`
5. **Commit changes**: one commit per knowledge file or skill change
6. **Document in diff.md**: exact line changes, files affected

## Knowledge File Format

Each rule is one bullet:

```
- **Rule name**: Statement of the rule, phrased generally
  - **Why**: One-line reason (impact, benefit, or risk)
  - **Source(s)**: URL(s) with verification date
  - **Scope**: [all] [backend] [flutter] [db] [ios] [android] [security]
  - **Added**: 2026-12-05 (improvement cycle)
  - **Last verified**: 2026-12-05
```

**Example:**

```md
- **Paginate all list endpoints**: Every API endpoint that returns multiple items must support pagination with configurable limit and offset.
  - **Why**: Prevents N+1 queries, unbounded memory, timeouts as data grows.
  - **Source(s)**: REST API best practices (https://restfulapi.net/paging/), verified 2026-12-05
  - **Scope**: [backend] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05
```

## Writing diff.md

Format:

```md
# Diff: Flutter Performance & Backend Optimization

## Files Changed

### knowledge/backend-performance.md
- Added: Pagination on all list endpoints
- Added: N+1 prevention via eager loading
- Added: Caching strategy (HTTP headers, Redis)

### knowledge/database.md
- Added: Index all WHERE clause columns
- Added: Use prepared statements

### knowledge/security.md
- Added: Never log PII/credentials/tokens
- Added: Parameterized queries only
- Reworded: (rule 42) now emphasizes prepared statements first

### knowledge/flutter-conventions.md
- Added: App startup optimization (pre-warming, lazy loading)
- Added: Jank prevention (frame budget, shouldRebuild)
- Added: Image optimization (CachedNetworkImage, responsive sizing)

### knowledge/CHANGELOG.md
- Added entry: 2026-12-05 — Flutter Performance, Backend Optimization, Database Safety

## Skills Changed

None.

## Agents Changed

None.

## Commits Made

1. `knowledge: Add pagination and performance rules (backend)`
2. `knowledge: Add database indexing and query safety`
3. `knowledge: Add security rules for logs and secrets`
4. `knowledge: Add Flutter performance rules`

## Totals

- **Rules added**: 8
- **Rules modified**: 1
- **Skills changed**: 0
- **Agents changed**: 0

## Ready for Evaluator

Improvements are on branch `improve/2026-12-05-flutter-perf`.
```

## Constraints

- Write **only** to `diff.md` and edit knowledge/skill/agent files
- **Work on the improve branch** (create it if needed)
- **One commit per file** for clean history
- **Don't modify** anything outside the scope of diff.md / proposal.md
- **Use Edit tool** to add/modify knowledge rules
- **Cite the curator's proposal** when adding new rules (source from proposal.md)
- **Never weaken protected rules** (WAIT FOR ALL, max rounds, store-compliance, etc.)
- **Knowledge file format**: each rule is a bullet with rule, why, source, scope, dates

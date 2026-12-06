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
- Routed parallel reviewers: code + security always; database, performance, UX/UI (and store-compliance) only when their files change; **release jobs** run all reviewers on opus over the diff since the last `release-*` tag (see `docs/factory-speed-rules.md`)
- Knowledge-based reviews citing best practices from `knowledge/*.md`
- Max 2 rework rounds (round 2 reruns only CHANGES reviewers + code); escalate to needs-human if issues remain

**Flutter factory adds:**
- Store compliance reviewer (Google Play + App Store policies)
- Retro curator after a rework round, an ESCALATE, or every 3rd merged job; otherwise one line in `factory/retro-log.md`

## Tech Stack and Commands (single source of truth — agents read this section)

- **Backend** (`/backend`): Java 21, Spring Boot 3.x, Maven wrapper.
  - Test: `cd backend && ./mvnw test` (full build incl. packaging: `./mvnw verify`)
  - Needs JDK 21. If the host JDK is older, run the same command in the JDK 21 image:
    `docker run --rm -v "$(pwd -W)/backend":/app -v voxa-m2:/root/.m2 -w /app maven:3.9-eclipse-temurin-21 ./mvnw test`
- **Mobile** (`/mobile`): Flutter stable, Dart 3, Riverpod, go_router, dio.
  - Test: `cd mobile && flutter analyze && flutter test`
- **Full stack**: `docker compose up -d --build` with a `.env` copied from `.env.example`.
- Project spec: `docs/voxa-spec.md`. Flutter conventions: `.claude/skills/flutter/SKILL.md`.

### UI work (Flutter)
- Any change to screens, widgets, or theme follows `.claude/skills/flutter/` §14A plus `ui-system.md` (tokens, skeleton loading, `AppToast`, motion, rubric) and `visual-review.md` (real screenshots: light, dark, large text).
- The app's identity lives in `mobile/DESIGN_SYSTEM.md`, which agents read before UI work. Changing it needs human approval of the direction.
- In both factories, reviewer-ui and reviewer-ux run only when presentation files changed; reviewer-ui passes at ≥ 85/100 (≥ 90 for release and design-foundation jobs).
- Every Flutter UI job runs the **visual loop** (`visual-review.md` §3A): run the app, capture real screenshots, independent reviewer-ui inspection, fix, repeat until it passes (max 4 iterations, then needs-human). UI is never approved from Dart source alone. Jobs that create or change `DESIGN_SYSTEM.md` stop for the owner's approval of the direction first (§3B).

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
- **WAIT FOR ALL**: never resume builder mid-round (all spawned reviewers)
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

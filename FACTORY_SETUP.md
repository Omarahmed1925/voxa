# Software Factory Setup Complete ✓

Your software factory is ready. Here's what was created:

## Files & Folders

### Core Documentation
- **CLAUDE.md** — Repo-wide instructions for Claude Code; defines tech stack & test command
- **FACTORY_SETUP.md** — This file; setup summary

### Factory Skill & Agents
- **.claude/settings.json** — Permissions for git, tests, file writes
- **.claude/skills/factory/SKILL.md** — The orchestrator skill; run with `/factory`
- **.claude/agents/spec-writer.md** — Agent to write feature specs
- **.claude/agents/builder.md** — Agent to implement features (can edit code)
- **.claude/agents/reviewer-security.md** — Security audit reviewer
- **.claude/agents/reviewer-ux.md** — UX experience reviewer
- **.claude/agents/reviewer-ui.md** — UI design reviewer
- **.claude/agents/reviewer-code.md** — Code quality reviewer
- **.claude/agents/approver.md** — Final decision maker

### Factory Runtime
- **factory/board.json** — Durable state; tracks job stages & verdicts
- **factory/dashboard.html** — Visual board (open in browser, polls board.json)
- **factory/backlog.md** — Queue of features (checkbox list)
- **factory/README.md** — Factory user guide & troubleshooting

## Usage

### View the Dashboard

```bash
cd factory
python3 -m http.server 8000
# Open http://localhost:8000/dashboard.html
```

### Run a Feature Through the Factory

```
/factory Add dark mode support
```

The orchestrator spawns:
1. **Spec-Writer** → writes spec.md
2. **Builder** → implements & writes build.md
3. **4 Parallel Reviewers** → each writes their review file
4. **Approver** → decides APPROVE or ESCALATE

If any reviewer says CHANGES, the builder loops back (max 2 rounds).
If all pass, it merges to main.

### Process Backlog Item

```
/factory next
```

Processes the first unchecked item in backlog.md.

### Approve a Needs-Human Job

```
/factory approve 001-dark-mode
```

### Send Back for Rework

```
/factory rework 001-dark-mode Fix the error message
```

## Architecture

```
        ┌──────────────────┐
        │     feature      │
        └─────────┬────────┘
                  ▼
        ┌──────────────────┐
        │   spec-writer    │
        │   opus · high    │
        └─────────┬────────┘
                  ▼
        ┌──────────────────┐
        │     builder      │◄────────────────────┐
        │   opus · high    │                     │
        └─────────┬────────┘                     │
   ┌────────┬────┴────┬──────────┬────────┐      │
   ▼        ▼         ▼          ▼        ▼      │
security  ux         ui         code     all    │
 high    medium   medium      medium   reviews  │
   │        │         │          │        │      │
   └────────┴────┬────┴──────────┴────┘  │      │
                 ▼                       │      │
         WAIT FOR ALL 4            any CHANGES: │
         reviews in                re-task     │
         round folder              builder     │
                 │                 (max 2)    │
                 ├─────────────────────────────┘
                 │ all PASS
                 ▼
        ┌──────────────────┐
        │     approver     │
        │   opus · high    │
        └─┬───────────────┬┘
  APPROVE │               │ ESCALATE
          ▼               ▼
  ┌─────────────┐ ┌─────────────┐
  │merge to main│ │needs-human  │◄── /factory approve
  └─────────────┘ └─────────────┘
```

## Key Features

✅ **Skill-driven orchestration** — `/factory` skill runs the loop from one Claude Code session
✅ **Parallel reviews** — 4 reviewers audit simultaneously
✅ **Durable state** — board.json + markdown files are authoritative (not agent memory)
✅ **Visual dashboard** — HTML board shows jobs moving through stages
✅ **Max 2 rounds** — fast feedback loop or escalate to human
✅ **Built-in backlog** — checkbox list in backlog.md
✅ **Rework capability** — send jobs back with feedback via `/factory rework`
✅ **Read-only reviewers** — no conflicts; only builder edits source
✅ **Customizable** — edit agents, skill, permissions per your needs

## What Makes This a Factory

1. **Repeatable** — `/factory` skill runs the same loop for every feature
2. **Parallel** — multiple reviewers audit at the same time
3. **Durable** — state survives session restarts; files are the source of truth
4. **Visual** — dashboard shows all in-flight work at a glance
5. **Automated** — orchestrator manages the loop; humans only on ESCALATE

## Next Steps

1. **Customize tech stack** — Edit `CLAUDE.md` with your language & test command
2. **Add backlog items** — Edit `factory/backlog.md` with your features
3. **Test a feature** — Run `/factory next` or `/factory <feature name>`
4. **Monitor** — Open `factory/dashboard.html` in a browser
5. **Adjust** — Modify agents or the skill based on your needs

## Tips

- Keep specs concise—2 minutes to read
- Use acceptance criteria in "when X, then Y" format
- Dashboard updates every 2 seconds; no manual refresh needed
- Only the main Claude Code session edits board.json (via the skill)
- Reviewers can't block each other; they run in parallel
- Use `/factory rework` early if feedback is clear

---

**Ready to run your first feature!** Try `/factory Add authentication` or `/factory next`.

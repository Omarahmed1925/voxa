EVAL: SKIPPED — no eval tasks yet

# Evaluation: Agent Output Contract + Log-Safety Verification
**Cycle**: 2026-12-06-output-files-log-capture · **Branch**: improve/2026-12-06-output-files-log-capture (uncommitted working tree vs HEAD 843d518 = main) · **Date**: 2026-12-06

## Why skipped
The Evaluation Gate (improve/SKILL.md) needs old-vs-new scores on eval tasks. `evals/tasks/` does not exist; only `evals/rubric.md` does, so no scores can be produced. As in the previous skipped cycle, the change is justified by the Evidence First criteria instead: lessons in the retros of 2 different jobs (001 retro.md:59-70 and 002 retro.md:85-91,108-112, plus 001 round-1/review-security.md:54; spot-checked, all match the proposal) and primary sources quoted in each rule.

## Read-only checks
1. **Scope of change** (`git diff --stat`): 8 files, +108/-17. Changed: knowledge/{security,database,flutter-conventions,swe-conventions}.md, .claude/skills/{factory,flutter-factory,improve}/SKILL.md, factory/board.json (cycle entry, orchestrator-owned), plus the untracked cycle folder. No files under backend/, mobile/ or CLAUDE.md changed. **Tests not run**: the CLAUDE.md commands (`./mvnw test`, `flutter analyze && flutter test`) would run identical code on old and new, so they cannot tell the two factories apart. — PASS
2. **Bounds**: 8 rule changes (new R1, R3, R4, R6, R7; modified R2, R5, R8) ≤ 10. 3 skill files, 0 agent files ≤ 3. These match proposal.md and diff.md. R4's condition was met: diff.md quotes the fetched PostgreSQL `log_error_verbosity` text. — PASS
3. **Protected rules**: WAIT FOR ALL, max 2 rounds, never merge on ESCALATE, only the orchestrator writes board.json, only the builder edits source, store-compliance blocks APPROVE: all untouched. The new steps only add stop/`needs-human` exits. "Only builder and retro-curator edit job files": the verbatim fallback excludes build.md and retro.md. For review files it repeats the practice already on main. — PASS (see N1)
4. **Rule format**: all 8 new/modified rules have Source URL + verified date, Scope, Added and Last verified. A grep of the added lines for Voxa, Gemini, conversation, omar, transcript, recording and speech found 0 matches. Libraries (pgjdbc, dio, Spring Boot) appear only as sourced facts. — PASS (see N4)
5. **Internal consistency**: the "MUST create" Spawning bullet and the "After the reviews" pointer both refer to Output Contract. "Every spawned review file" correctly leaves out the orchestrator-written SKIPPED and carried-over files from Routing. The Precondition "agents list Write in tools:" holds for all 15 agents. flutter-factory's Subagent Delegation now matches factory. — FAIL, 1 blocking defect (B1)

## Defects
- **B1 (blocking)**: in the Output Contract fallback step 1 (factory and flutter-factory SKILL.md) and in improve/SKILL.md ("provenance first line"), the line `Recorded by the orchestrator: ...` must be the file's **first line**. This conflicts with the existing formats, which require the verdict on line 1: reviewer-*.md ("Write `VERDICT: ...` first"), approver.md (decision on the first line; SKIPPED is detected by the first line) and step 9's verdict check. A recorded review or decision.md would no longer start with its verdict. Precedent: 002 round-1/review-ui.md keeps `VERDICT: CHANGES` on line 1 and puts the provenance note on line 3. Fix: copy the agent's first line (verdict/decision) as-is, then add the provenance line right after it.
- **N1 (non-blocking)**: the fallback now also lets the orchestrator record spec.md and decision.md (on main it covered review files only). This is acceptable because it is verbatim and never paraphrased, but the approver should accept the extension explicitly, since decision.md gates the merge.
- **N2 (non-blocking)**: the "Preconditions" heading says "before the spec-writer", but the section forbids creating a branch or folder, and the step lists create those at steps 2-3 without referencing Preconditions. Suggest adding a step 0, "Check Preconditions", in both factories.
- **N3 (non-blocking)**: improve "Cycle start" requires the cycle folder and branch to exist, but the loop never says when they are created. Creation is implied before the check.
- **N4 (non-blocking)**: R8 keeps its old URL-less source "Unit Testing Best Practices". This predates the cycle; the added Testcontainers source has a URL.
- **N5 (non-blocking)**: step 8 and "After the reviews" both check the review files. This is redundant but consistent.

## Recommendation
**Evaluation gate not applicable (no eval tasks).** Evidence First, bounds, generalization and protected-rule checks pass. **Fix B1 before ADOPT.** It is a one-sentence change in 3 skill files. Then the approver can decide on the evidence-first basis.

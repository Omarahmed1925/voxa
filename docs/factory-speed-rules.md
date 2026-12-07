# Factory speed rules (from Omar)

Speed up both factories. These are factory-rule changes from the human, so apply
them directly — no /improve cycle needed. Commit as `perf(factory): faster loop`.

1. Output size caps — add a "Length limit" section to each agent and enforce it:
   - spec-writer: spec.md ≤150 lines. Acceptance criteria + key technical
     decisions + out of scope. Don't restate docs/voxa-spec.md or other docs;
     reference them.
   - builder: build.md ≤60 lines. Files changed, tests, criteria checklist,
     and only the last ~15 lines of test output.
   - every reviewer: ≤40 lines. VERDICT first, then only issues (severity,
     file:line, fix). No restating the spec, no praise sections.
   - approver: decision.md ≤30 lines. retro-curator: retro.md ≤30 lines.

2. Reviewer routing — in both factory skills, before spawning reviewers, the
   orchestrator runs `git diff --name-only main...<branch>` and spawns only
   the reviewers that apply:
   - always: reviewer-code, reviewer-security
   - reviewer-database: migrations, entities, repositories, SQL changed
   - reviewer-performance: queries, list/pagination code, network layer,
     or widgets with lists/animations changed
   - reviewer-ux + reviewer-ui: presentation files changed (keep the existing
     presentation-files rule)
   - reviewer-store-compliance: AndroidManifest, Info.plist, build.gradle,
     permissions, auth/account, payments, privacy, or analytics changed, or
     the job is marked "release"
   Reviewers that don't apply get a `VERDICT: SKIPPED` file with a one-line
   reason (keep the existing convention), recorded as "skipped" in board.json.
   WAIT FOR ALL applies to the reviewers that were spawned.

3. Model tiers (frontmatter):
   - builder: opus, high
   - reviewer-security: opus, medium
   - spec-writer, approver, reviewer-code, reviewer-store-compliance,
     design-researcher: sonnet, medium
   - reviewer-ux, reviewer-ui, reviewer-performance, reviewer-database: sonnet, low
   - retro-curator: sonnet, low
   (improve-loop agents — researcher, curator, skill-editor, evaluator — stay
   as they are.)

4. Round 2: rerun only the reviewers that returned CHANGES, plus reviewer-code.
   Round-1 PASS verdicts carry over unless the builder touched files in that
   reviewer's area.

5. Builder speed:
   - While working, run only the affected tests (single test class/file).
     Run the full CLAUDE.md suite once before committing.
   - Run `flutter build apk` only if android/ or Gradle files changed;
     otherwise analyze + test is enough.
   - Read only the Flutter skill sections relevant to the files being changed,
     not the whole skill each round.

6. Retro: only after a rework round, an ESCALATE, or every 3rd merged job.
   Otherwise append one line to factory/retro-log.md.

7. Orchestrator: don't read all knowledge/*.md at setup. Pass each agent only
   the knowledge files for its area.

8. CI: add Gradle caching (gradle/actions/setup-gradle) and pub cache in
   .github/workflows/ci.yml.

9. Release job type: when a job is marked release, run ALL reviewers on the
   full diff since the last release tag, with opus for every reviewer
   (UI pass threshold ≥90).

10. Screenshots (added 2026-12-07; job 003's evidence alone was 19 MB):
    - JPEG, at most 720 px wide, quality about 80. Use
      `factory/tools/evidence_jpeg.py`.
    - At most 6 committed per job in `factory/<job>/evidence/`.
    - Everything else, including visual-loop iterations, goes in the
      git-ignored `factory/<job>/evidence/_scratch/`.
    - Details: `.claude/skills/flutter/visual-review.md` §1–2.

Protected rules stay unchanged: wait for all spawned reviewers, max 2 rounds,
never merge on ESCALATE, only the orchestrator writes board.json, only the
builder edits source.

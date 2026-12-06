DECISION: ADOPT

Cycle 2026-12-06-output-files-log-capture: agent output contract + real-stack log-capture tests.

- **Basis:** evidence first, with no eval gate. eval.md records `EVAL: SKIPPED — no eval tasks yet` because evals/tasks/ doesn't exist.
- **Evidence:** both lessons appear in the retros of 2 different jobs (001, 002); see research/retros.md. Each rule cites a primary source with a URL, verified 2026-12-06; see research/log-capture-sources.md.
- **Bounds:** 8 rule changes (≤ 10); 3 skill files, 0 agent files (≤ 3).
- **Protected rules:** none weakened (eval.md check 3). The new steps only add stop or `needs-human` exits. The verbatim fallback excludes build.md and retro.md, so only their owners write them.
- **Blocking defect B1:** fixed after eval. A recorded file keeps the agent's VERDICT/DECISION/EVAL line as line 1. N2 (step 0 Preconditions) and N3 (when the cycle folder and branch are created) were also fixed (diff.md "Fixes after eval").
- **N1 accepted:** the verbatim fallback now also covers spec.md and decision.md. It records only what the agent itself returned and keeps its first line, so a decision is never authored by the orchestrator.
- **N4, N5:** left as is. The old source without a URL in the mock rule predates this cycle, and the duplicate file check is consistent.

Carried to the next job (app follow-ups, not rules):
1. The mobile HTTP-logging test injects its own logPrint, so the production logger branch is untested. Capture through debugPrint instead.
2. Trace the unexplained device-log `ServerException(... INVALID_CREDENTIALS ...)` line to its sink and cover it with capture.
3. Run the mobile error paths under capture, with a negative control.
4. Set `log_error_verbosity=terse` on the compose and managed Postgres.
5. Capture FlutterError.onError / PlatformDispatcher.onError output in tests.

Next-cycle candidate (dropped here because of the 3-file cap): add the "MUST create output_file" line to the remaining 13 agent definitions.

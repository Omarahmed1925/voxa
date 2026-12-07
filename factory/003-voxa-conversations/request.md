# Request — 003-voxa-conversations

Release: no

Voxa stage 3 — Conversations CRUD + Home screen (docs/voxa-spec.md, build order step 3).

Source of truth: docs/voxa-spec.md (data model, API, screens). Build a vertical slice that runs end to end: backend conversation endpoints + DB migration, and the Flutter Home screen listing the user's conversations with create / rename / delete, wired to the authenticated API from stage 2.

Constraints:
- No AI calls in this stage (chat is stage 4). No GEMINI_API_KEY anywhere in mobile.
- Follow .claude/skills/flutter/SKILL.md §14A + ui-system.md (skeleton loading, AppToast, motion tokens). mobile/DESIGN_SYSTEM.md does not exist yet (separate backlog item): use the existing app theme; do not redesign existing screens.
- Every conversation endpoint is scoped to the authenticated owner; another user's id returns 404, not 403.

Carry forward (must be addressed or explicitly deferred with a reason in build.md):
- factory/002-voxa-auth/decision.md "Carry-forward to next job" items (incl. in-memory secure-storage token cache, stale-session TOKEN_INVALID race).
- factory/improvements/2026-12-06-output-files-log-capture/decision.md follow-ups 1–5:
  1. mobile HTTP-logging test must capture through debugPrint on the production logger branch;
  2. trace the device-log `ServerException(... INVALID_CREDENTIALS ...)` line to its sink and cover it with capture;
  3. mobile error paths under log capture + a recorded negative control;
  4. Postgres `log_error_verbosity=terse` in docker compose;
  5. capture FlutterError.onError / PlatformDispatcher.onError output in tests.

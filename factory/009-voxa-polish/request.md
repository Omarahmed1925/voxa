# Request: Voxa stage 9 — Tests, CI, README, polish (final development stage)

Factory: flutter-factory. Release: no (the release job follows). UI job: yes (polish of carried-forward UI items).
Source: docs/voxa-spec.md "Build order" step 9, "DevOps & docs", "Acceptance criteria"; the carry-forward lists in factory/*/decision.md (001–008); factory/backlog.md release blockers that can be done in code now.
Builds on stage 8; the builder starts only after job 008 is merged into main. Specs of 007 and 008 are on their branches until merged.

Scope:
- Acceptance-criteria audit against docs/voxa-spec.md: every item verified with evidence (command output or test), gaps fixed.
- docs/openapi.yaml in sync with the backend (generated or checked by a test that compares it with springdoc output).
- README: everything in "DevOps & docs" (Mermaid architecture, env vars table, free Gemini key, enabling images with billing, API summary, screenshots from docs/screenshots refreshed to ≤ 6 JPEGs, Security decisions: server-side key, JWT refresh flow, rate limiting).
- CI: backend build+test and mobile format/analyze/test already exist — add what is missing (e.g. a grep gate that no Gemini key/host appears under mobile/, `flutter analyze --fatal-infos` if clean, caching) without slowing CI much.
- Close open carry-forward items from decisions 001–008 that are code-level (e.g. shared timer-thread lock, countdown contrast, caret at 200%, in-memory token cache, stale-session TOKEN_INVALID race, mobile log-capture through debugPrint, Postgres log_error_verbosity=terse). List any item deliberately left for the release job with the reason.
- Release-prep that is pure code/config and safe now: Android auto-backup exclusion for secure storage, iOS deployment target 15.0, iOS privacy manifest (PrivacyInfo.xcprivacy) skeleton, an in-app "Report this reply" action for AI replies (Play AI-content policy) and a first-use consent screen naming Google Gemini (Apple 5.1.2(i)) if the spec-writer judges them in scope; otherwise list them for the release job.
- Tests: fill gaps (unit tests for repositories/providers, widget tests for login and assistant screen per the spec).

Constraints: same as earlier jobs (backend-only key, no content in logs, factory rules, squash merge, no DESIGN_SYSTEM.md edits without the owner — collect proposals in build notes).

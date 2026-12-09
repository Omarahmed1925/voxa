# Request: Voxa stage 8 — Rate limiting + usage screen

Factory: flutter-factory. Release: no. UI job: yes (Profile/usage screen).
Source: docs/voxa-spec.md "Build order" step 8, data model `usage_counters`, "Usage" (`GET /me/usage`, daily limits, 429 DAILY_LIMIT_REACHED), "Mobile — screens" 6 (Profile with usage bars, logout).
Builds on stage 7 (images, `GET /me/usage` returning `{imageGenerationEnabled}`); the builder starts only after job 007 is merged into main. The spec may rely on the 007 spec (factory/007-voxa-images/spec.md on branch factory/007-voxa-images).

Scope:
- Backend:
  - `usage_counters (user_id, date, chat_count, image_count)` with an atomic per-day increment (no lost updates under concurrency); limits 30 chat / 5 image per user per day, configurable in application.yml; exceeded → HTTP 429 `DAILY_LIMIT_REACHED` (with a retry hint to the next UTC day boundary).
  - Counted endpoints: `/chat`, `/chat/stream`, `/image`, `/assist` (by resolved intent). Failed AI calls do not consume quota (define the exact rule).
  - `GET /me/usage` extends 007's shape: today's counts, limits, imageGenerationEnabled.
  - Login/register rate limiting and lockout (carried from job 002).
  - Per-user cap on concurrent chat streams (job 006 security LOW 1).
- Mobile:
  - Profile screen: display name, today's usage bars (chat x/30, images x/5 or "disabled"), logout.
  - A friendly limit-reached state on Assistant/Gallery actions (429 DAILY_LIMIT_REACHED) with when it resets.
  - Usage refreshes after each counted action.

Carry forward: factory/006-voxa-streaming/decision.md and factory/007-voxa-images/decision.md follow-ups that belong here.
Constraints: same as jobs 006–007 (backend-only key, no content in logs, factory rules, squash merge, no DESIGN_SYSTEM.md edits without the owner).

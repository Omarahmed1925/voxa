# Request — 004-voxa-chat

Release: no

Voxa stage 4 — Non-streaming Gemini chat + Assistant screen with text input (docs/voxa-spec.md build order step 4).

Stacked on job 003 (branch factory/003-voxa-conversations, APPROVED, merge pending CI). This worktree (`F:/p/voxa-004`, branch factory/004-voxa-chat) is based on 003's head. If 003 changes before merge, the orchestrator rebases this branch.

Scope (from docs/voxa-spec.md; the spec is the source of truth):
- Backend: `messages` table (V4), `AiProvider` interface + `GeminiProvider` (REST via RestClient; model id from GEMINI_CHAT_MODEL; systemInstruction persona; last 20 messages as context; 30s timeout; one retry with backoff on 5xx; Gemini 429 → our 503 AI_PROVIDER_BUSY), `GET /conversations/{id}/messages` (paginated), `POST /conversations/{id}/chat` (non-streaming). Owner-scoped exactly like stage 3 (404 for foreign/unknown ids). Auto-title the conversation from the first message if still "New chat".
- Mobile: Assistant screen (open a conversation from Home — replaces the temporary "Chat arrives soon" toast), message list (user/assistant bubbles; text only), text input + send, sending/typing state, error + retry per message, paginated history load. Uses the approved design system (mobile/DESIGN_SYSTEM.md) and shared components — no design-direction change, so no §3B gate; the visual loop (§3A) applies.
- Out of scope: streaming/SSE (stage 6), voice/STT/TTS (stage 5), images (stage 7), rate limiting (stage 8).

Constraints:
- GEMINI_API_KEY stays backend-only; the Flutter app never calls the AI provider. Never read .env; tests mock AiProvider and use JSON fixtures for Gemini mapping. No real Gemini calls in tests or CI.
- Message content is user data: never logged (log-capture test with negative control per knowledge/security.md), never in error bodies.
- Check current official Gemini API docs for request/response shape and a sensible default model id for .env.example (cite URL + date).

Carry forward: factory/003-voxa-conversations/decision.md "Carry-forward to next job" — address the items touching code this job changes (at least: FAB bottom padding, rename error assertive announcement, home_screen TextStyle via theme, security LOW 1 stale-token retry, security LOW 2 relative-import isolation test, privacy notes for message content in README "Pending before release"); defer the rest with reasons.

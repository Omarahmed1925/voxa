# Request: Voxa stage 6 — Streaming chat via SSE

Factory: flutter-factory. Release: no. UI job: yes (Assistant screen).
Source: docs/voxa-spec.md "Build order" step 6, "Backend — AI provider", "Backend — endpoints" (`POST /conversations/{id}/chat/stream`), "Mobile — screens" 4 (assistant bubbles stream text live).

Scope:
- Backend: `POST /api/v1/conversations/{id}/chat/stream` returns Server-Sent Events. It streams tokens from Gemini `:streamGenerateContent?alt=sse` (key in `x-goog-api-key`, behind `AiProvider`/`GeminiProvider`) and saves the final user and assistant messages (plus the auto-title) when the stream completes. Same validation, owner scoping (identical 404), error mapping (AI_PROVIDER_BUSY, AI_PROVIDER_ERROR), timeouts and context window as the non-streaming endpoint. Define what is persisted when the client disconnects or the provider fails mid-stream. No DB connection is held while streaming.
- Mobile: the Assistant screen uses the stream. The assistant bubble fills in live. Voice (job 005) reads the reply aloud once it is complete. Errors mid-stream keep the partial text visible and offer Retry. Respect reduced motion and screen readers (announce once at completion, not per token).
- `dev-fake-ai` streams canned chunks so the stream can be screenshotted without a key.
- The non-streaming endpoint stays (fallback and tests).

Carry forward (decide which belong here): factory/004-voxa-chat/decision.md and factory/005-voxa-voice/decision.md carry-forward lists, especially:
- the Tomcat `org.apache.coyote.http11` logger pin;
- the idempotency of retries;
- the composer rebuild on every keystroke;
- the thinking-indicator RepaintBoundary;
- the Retry-After hint.

Constraints: the Gemini key stays backend-only; the app never calls the AI provider. Message content, tokens and keys never appear in logs (real-stack log-capture test with a negative control, knowledge/security.md). Factory rules per CLAUDE.md and docs/factory-speed-rules.md (evidence local, ≤ 6 review shots, squash merge).

# Project: "Voxa" — AI Voice Assistant (Flutter + Spring Boot + Gemini)

Build a production-quality, portfolio-grade full-stack app: a voice assistant where users speak to an AI, get spoken + streamed text replies, and (optionally) generate images by voice. The Flutter app must NEVER call the AI provider directly — all AI calls go through a Spring Boot backend that hides the API key, authenticates users, stores history, and enforces rate limits.

## Repo structure (monorepo)
/backend   → Spring Boot service
/mobile    → Flutter app
/docs      → openapi.yaml, architecture diagram (Mermaid), screenshots placeholder
docker-compose.yml, README.md, .github/workflows/ci.yml, .env.example

## Backend — tech
- Java 21, Spring Boot 3.x, Maven
- Spring Web, Spring Security 6 (stateless JWT: access + refresh tokens, BCrypt passwords) — use SecurityFilterChain beans, NOT the removed WebSecurityConfigurerAdapter
- Spring Data JPA + PostgreSQL 16, Flyway migrations
- springdoc-openapi (Swagger UI at /swagger-ui.html)
- Bean Validation, Lombok optional, MapStruct or manual mappers — entities never leave the service layer, controllers return DTOs
- Global error handling with @RestControllerAdvice → consistent JSON: { "code": "...", "message": "...", "timestamp": "..." }

## Backend — AI provider (Google Gemini)
- Call the Gemini REST API directly via Spring WebClient/RestClient:
  https://generativelanguage.googleapis.com/v1beta/models/{model}:generateContent
  and :streamGenerateContent?alt=sse for streaming. Auth header: x-goog-api-key.
- Env vars: GEMINI_API_KEY, GEMINI_CHAT_MODEL, GEMINI_IMAGE_MODEL, IMAGE_GENERATION_ENABLED (default false).
  Never hardcode model names; check the current Gemini docs for valid model IDs and put sensible defaults in .env.example.
- Map conversation history to Gemini's format: roles "user" and "model", content in "contents[].parts[].text";
  the assistant persona goes in "systemInstruction" (friendly, concise voice-assistant replies suitable for being read aloud).
- Wrap all calls behind an `AiProvider` interface with a `GeminiProvider` implementation, so OpenAI or others can be added later.
- Image generation: implement it in GeminiProvider (response returns inline base64 image data → decode, save to local
  /uploads storage behind a StorageService interface, serve via GET /api/v1/images/{id}, store that URL in messages.image_url).
  Guard it with IMAGE_GENERATION_ENABLED (image generation is not available on Gemini's free tier):
  when false, /image returns 503 with code "IMAGE_GENERATION_DISABLED", /assist always answers with text,
  and GET /me/usage includes "imageGenerationEnabled": false so the Flutter app hides/disables image features
  and the Gallery shows a friendly "coming soon" state.
- Handle Gemini 429 RESOURCE_EXHAUSTED distinctly from our own per-user 429: return 503 with code "AI_PROVIDER_BUSY"
  and a retry-after hint.
- Timeouts: 30s for chat, 60s for images; one retry with backoff on 5xx from Gemini.

## Backend — domain & tables
- users (id, email unique, password_hash, display_name, created_at)
- refresh_tokens (id, user_id, token_hash, expires_at, revoked)
- conversations (id, user_id, title, created_at, updated_at)
- messages (id, conversation_id, role [USER|ASSISTANT], content, type [TEXT|IMAGE], image_url nullable, created_at)
- usage_counters (user_id, date, chat_count, image_count) — for daily limits

## Backend — endpoints (all under /api/v1)
Auth:
- POST /auth/register, POST /auth/login → { accessToken, refreshToken, user }
- POST /auth/refresh, POST /auth/logout
Conversations:
- GET /conversations (paginated), POST /conversations, DELETE /conversations/{id}
- GET /conversations/{id}/messages (paginated)
AI:
- POST /conversations/{id}/chat → full reply (non-streaming)
- POST /conversations/{id}/chat/stream → Server-Sent Events, streams tokens, saves final message when done
- POST /conversations/{id}/image → generates image from prompt, stores message with image_url (feature-flagged)
- POST /conversations/{id}/assist → auto-detect intent: ask the model whether the user wants an image or a text answer, then route accordingly (text only when images are disabled)
Images:
- GET /images/{id} → serves stored image (owner only)
Usage:
- GET /me/usage → today's counts, limits, and imageGenerationEnabled flag

## Backend — rules
- Rate limit per user per day: 30 chat requests, 5 image requests (configurable in application.yml). Exceeded → HTTP 429 with code "DAILY_LIMIT_REACHED".
- Users can only access their own conversations and images. Another user's id answers exactly like an unknown id: 404 (for conversations, `CONVERSATION_NOT_FOUND`), so ids are never confirmed. (Amended in stage 3; it said 403.)
- Conversation title auto-generated from the first user message.
- Send the last 20 messages of the conversation as context to the chat model.
- Profiles: `dev` (local docker Postgres) and `prod` (env vars). CORS enabled for dev.
- Tests: JUnit 5 + Mockito unit tests for services; @WebMvcTest for controllers; Testcontainers integration test for auth + chat flow (mock the AiProvider). Unit-test the Gemini request/response mapping with sample JSON fixtures.

## Mobile — tech
- Flutter (latest stable), Dart 3, null-safe
- State management: Riverpod (or Bloc — pick one and be consistent)
- Clean architecture: data (api, dto, repositories) / domain (models) / presentation (screens, widgets, providers)
- dio with interceptors: attach Bearer token, auto-refresh on 401 then retry once, log in debug only
- flutter_secure_storage for tokens
- speech_to_text for voice input, flutter_tts for spoken replies
- SSE streaming handled via dio stream response
- go_router for navigation
- Base URL via --dart-define (default http://10.0.2.2:8080 for Android emulator). Allow cleartext only in debug manifest.

## Mobile — screens
1. Splash → checks token, routes to Login or Home
2. Login / Register (validation, loading, error states)
3. Home: list of conversations (pull to refresh, swipe to delete, new chat FAB)
4. Assistant screen (main):
   - Big animated mic button; live transcription shown while speaking
   - Messages list: user bubbles, assistant bubbles that stream text live, image messages with cached network image + tap to fullscreen
   - Assistant reply is read aloud via TTS (toggle on/off in app bar)
   - Text input fallback for typing
   - Typing/thinking indicator
   - Error handling: DAILY_LIMIT_REACHED → "Daily limit reached", AI_PROVIDER_BUSY → "AI is busy, try again in a moment", network errors → retry option
   - Hide/disable image actions when imageGenerationEnabled is false
5. Gallery: grid of all generated images across conversations ("coming soon" state when images are disabled)
6. Profile: display name, today's usage bars (chat x/30, images x/5 or "disabled"), logout
- Polished modern UI: Material 3, light + dark theme, smooth animations, consistent spacing. Microphone permission handled gracefully on Android & iOS.
- Tests: unit tests for repositories/providers, widget tests for login and assistant screen.

## DevOps & docs
- docker-compose.yml: postgres + backend (backend Dockerfile multi-stage), uploads volume
- GitHub Actions: build + test backend, `flutter analyze` + `flutter test` for mobile
- README: project overview, features, architecture diagram (Mermaid: Flutter → Spring → Gemini / Postgres), setup steps,
  env vars table, how to get a free Gemini API key from Google AI Studio, how to enable image generation (requires billing),
  API summary, screenshots section, and a "Security decisions" section explaining why the API key lives on the server,
  the JWT refresh flow, and rate limiting
- docs/openapi.yaml kept in sync with the backend

## Build order (vertical slices — each must run end-to-end before the next)
1. Scaffold both projects + docker-compose + health endpoint, Flutter hits it
2. Auth (register/login/refresh/logout) backend + Flutter screens + token storage
3. Conversations CRUD + Home screen
4. Non-streaming Gemini chat + Assistant screen with text input
5. Voice input (STT) + TTS replies
6. Streaming chat via SSE
7. Image generation (feature-flagged) + /assist intent routing + Gallery
8. Rate limiting + usage screen
9. Tests, CI, README, polish

## Acceptance criteria
- `docker compose up` starts backend + DB with zero manual steps besides .env
- Flutter app runs on Android emulator against local backend
- App works fully on Gemini's free tier with IMAGE_GENERATION_ENABLED=false
- No GEMINI_API_KEY anywhere in the mobile code or git history
- All endpoints documented in Swagger and openapi.yaml
- All tests pass in CI
- Code is clean, consistently named, and commented where logic is non-obvious

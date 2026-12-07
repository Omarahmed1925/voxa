# Spec 004 - Voxa chat: non-streaming Gemini + Assistant screen (text)

Release: no. Flutter factory, development job, stacked on 003. Source of truth: `docs/voxa-spec.md` (AI provider, tables, endpoints, step 4).

## User story
As a signed-in user I open a conversation from Home, type a message and get the assistant's reply, and I can scroll back through history, so that I can chat with Voxa by text.

## Scope / non-goals
In: V4 `messages`, `AiProvider` + `GeminiProvider`, `GET /conversations/{id}/messages`, `POST /conversations/{id}/chat`, auto-title, Assistant screen (text only), Home navigation.
Out: SSE/streaming (stage 6), voice/STT/TTS (5), images and `type=IMAGE` use (7), rate limiting / `DAILY_LIMIT_REACHED` / usage (8), account deletion, message edit/delete/copy, retrying on the server, `/assist`.

## Backend

### Migration `V4__messages.sql` (forward-only; do not edit V1-V3)
`messages(id uuid PK, conversation_id uuid NOT NULL FK conversations ON DELETE CASCADE, role varchar(9) CHECK IN ('USER','ASSISTANT'), content text NOT NULL CHECK (char_length(content) BETWEEN 1 AND 8000), type varchar(5) NOT NULL DEFAULT 'TEXT' CHECK IN ('TEXT','IMAGE'), image_url text NULL, created_at timestamptz NOT NULL)`. Index `ix_messages_conversation_created (conversation_id, created_at DESC, id DESC)` (serves paging, context window and cascade). Comment: `content` is user data, never logged. Hibernate `ddl-auto: validate` must pass.

### Entities / packages
New package `com.omar.voxa.message` (`Message`, `MessageRole`, `MessageType`, `MessageRepository`, `ChatService`, `MessageController` or methods on `ConversationController` (builder's choice, keep OpenAPI tag "Conversations"), `dto/`) and `com.omar.voxa.ai` (`AiProvider`, `AiMessage`, `AiProperties`, `AiProviderException` hierarchy, `GeminiProvider`, `GeminiMapper`). Entities never leave the service. `toString` of `Message` and DTOs with content is redacted (same pattern as `Conversation`). Every repository query takes the owner via the conversation (`findByIdAndUserId` first).

### AiProvider
`String chat(String systemPrompt, List<AiMessage> history)` (AiMessage = role USER|ASSISTANT + text; last element is the new user message). No Gemini types outside `ai`. `GeminiProvider` uses `RestClient` with explicit connect timeout 5s and read timeout 30s (`voxa.gemini.chat-timeout`, default PT30S), base URL `voxa.gemini.base-url` (default `https://generativelanguage.googleapis.com`, overridable in tests), key sent only in header `x-goog-api-key`, never in URL, logs or exceptions.

### Gemini mapping (documented generateContent shape; NOT verified online)
`POST {base}/v1beta/models/{GEMINI_CHAT_MODEL}:generateContent`. Body: `{"systemInstruction":{"parts":[{"text":PERSONA}]},"contents":[{"role":"user"|"model","parts":[{"text":...}]}]}`. Reply: `candidates[0].content.parts[*].text` concatenated. Treat as a failure (AI_PROVIDER_ERROR): no candidates, empty text, `promptFeedback.blockReason`, or `finishReason` of SAFETY/other non-text block. ASSISTANT maps to `"model"`. Persona (constant, in `GeminiPersona` or yml): friendly, concise, plain text suitable for being read aloud, answer in the user's language.
TODO (builder, no web access): the model id and the exact request/response field names were not checked against https://ai.google.dev/gemini-api/docs (today 2026-12-07). Take the model only from `GEMINI_CHAT_MODEL`; never hardcode it. Leave `.env.example` value as the existing `TODO-confirm-current-model-id` with a comment saying to confirm it at https://ai.google.dev/gemini-api/docs/models; leave a `TODO(verify against official docs)` in `GeminiMapper`, and list it in `build.md` as an open item for the owner. Blank or TODO model/key: `GeminiProvider` throws AI_PROVIDER_ERROR (logged once at WARN without values), the app still starts.

### Context window
Context = the last 20 stored messages (ordered by `created_at, id`) plus the new user message, capped at 20 messages total (drop oldest). The first element sent must be role user (drop leading assistant messages). Text only; `IMAGE` rows are skipped.

### Retry / errors
One retry after 500 ms backoff on Gemini 5xx or connection failure (not on timeout, not on 4xx, never on 429). Total worst case about 61 s; documented.
New `ErrorCode`s (messages written in the enum, never from exception text): `AI_PROVIDER_BUSY` 503 "The AI is busy, try again in a moment." with a `Retry-After` header (seconds, from Gemini's retry hint if any else 30); `AI_PROVIDER_ERROR` 502 (Gemini 4xx/5xx after retry, timeout, blocked or empty answer, unconfigured). Gemini 429 / `RESOURCE_EXHAUSTED` -> AI_PROVIDER_BUSY. Our own 429 `DAILY_LIMIT_REACHED` is not added here. Error bodies stay `{code,message,timestamp}`: no prompt, reply, upstream body or key.

### Endpoints (all `/api/v1`, bearer auth, owner-scoped: foreign or unknown conversation id -> 404 `CONVERSATION_NOT_FOUND`, same body; malformed id -> 400)
- `GET /conversations/{id}/messages?size=30&before={messageId}`: keyset paging, newest page first. `size` 1-50 default 30 (400 otherwise). `before` is a message id of this conversation (unknown/foreign -> 400 VALIDATION_ERROR). Response `{items:[MessageResponse], size, hasMore}`; items are chronological (oldest first) within the page; `before` = the first item's id of the page already held. No COUNT (fetch size+1).
- `POST /conversations/{id}/chat` body `{ "content": string }`, strip()ed, 1-4000 code points, no blank (400 VALIDATION_ERROR; control chars other than `\n` `\t` rejected). Response `201` `{ "userMessage": M, "assistantMessage": M, "conversation": ConversationResponse }`; `M = {id, role, type, content, imageUrl (null), createdAt}`.

### Transactions and failure semantics
1. Short read-only tx: load conversation by (id, user) and the last 19 messages. No DB transaction or connection is held during the HTTP call to Gemini.
2. Call `AiProvider`. 3. One `@Transactional` write: insert the user message and the assistant message (`createdAt` from `Clock`, assistant strictly after user, +1 microsecond at least), auto-title, bump `conversations.updated_at`.
If step 2 fails nothing is written: the user message is NOT stored, the client keeps the text and retries, so a retry never creates a duplicate user message. A concurrent chat to the same conversation is accepted (last writer interleaves; no lock). A conversation deleted during step 2 -> step 3 finds none -> 404.
Auto-title: in step 3, if the title equals `ConversationRules.DEFAULT_TITLE` ("New chat"), set it from the user text: strip, collapse whitespace and remove control chars, truncate to 100 code points (a renamed title is never overwritten). Prefer a conditional update to avoid overwriting a rename that raced in.

### Privacy
Message content, prompts and replies are never logged at any level (including Hibernate SQL parameter logging and RestClient logging) and never in error bodies. Logs carry ids, role, counts and durations only. Update README "Pending before release" (see carry-forward 12), env table, and "how to get a Gemini key".

## Mobile (`mobile/`, follow `.claude/skills/flutter` §14A, `ui-system.md`, `DESIGN_SYSTEM.md`; no new direction, so no §3B gate)

Layers, matching existing naming: `domain/models/message.dart`, `message_page.dart`, `domain/repositories/chat_repo.dart`, use cases `get_messages`, `send_message`; `data/dto`, `data_sources/chat_remote_data_source(_impl)`, `mappers`, `repositories/chat_repo_impl`; `presentation/providers/chat_view_model.dart`; `presentation/screens/assistant_screen.dart` (+ widgets in `lib/widgets` only if shared). Endpoints in `api_endpoints.dart`; new codes in `api_error_codes.dart` with friendly texts: `AI_PROVIDER_BUSY` "AI is busy, try again in a moment", `AI_PROVIDER_ERROR` "The assistant could not answer. Please try again." Route `AppRoutes.chat = '/chat/:id'` (go_router, inside the auth redirect rules). The app never calls Gemini and holds no key.

Navigation: tapping a Home row (and a newly created conversation from the FAB) opens `/chat/:id`; remove the `chatSoon` toast and its test/specimen reference. Back returns to Home; Home refreshes the list on return (title and order changed).

States (each has a widget test and a screenshot):
- Empty conversation: friendly empty state with 2-3 tappable example prompts that fill the input.
- History loading: message-shaped skeletons (no spinner-only screen); load error: inline error with Retry; `CONVERSATION_NOT_FOUND` -> toast and pop to Home.
- Loaded: user bubbles right (primary), assistant bubbles left (surface), text selectable, newest at the bottom (reversed list, `reverse: true`).
- Pagination upward: when scrolled near the oldest loaded message and `hasMore`, fetch with `before`; show a small skeleton row at the top; scroll position must not jump; a failed page load shows an inline "Couldn't load earlier messages - Retry".
- Sending: the user bubble appears at once (optimistic, local id), input cleared, send disabled while a reply is pending (one in flight per conversation); field stays editable.
- Assistant thinking: an assistant-side three-dot indicator below the user bubble; announced once politely ("Assistant is thinking"). Reduced motion (`MediaQuery.disableAnimations`): static dots, no animation.
- Failure per message: the user bubble is marked failed with the mapped message and a Retry button (and Delete/discard); retry resends the same text; success replaces the local bubble with the server messages (no duplicate). AI_PROVIDER_BUSY shows the busy text; network errors show the standard offline text. Failed messages are not persisted across leaving the screen (documented).
- Input: multiline 1-5 lines, send button disabled when blank, max 4000 chars with counter shown only near the limit; keyboard action inserts newline, send via button. The composer sits above the keyboard (`resizeToAvoidBottomInset`, SafeArea, no overflow at 200% text with keyboard open, large font, landscape, tablet width max-width 720 centered). Tapping the list dismisses the keyboard; a "jump to latest" button appears when scrolled up.
- A11y: bubbles use `Semantics` labels "You said ..." / "Assistant said ..."; tap targets >= 48dp; failure and thinking use polite live regions; contrast per tokens in light and dark; all spacing, colors and text styles from theme tokens (no hardcoded colors or `TextStyle(color:)`).
- Session end (401 after refresh failure) behaves as on Home.

## Carry-forward from 003 `decision.md`
| # | Item | Action | Why |
|---|---|---|---|
| 1 | FAB covers last rows | DO | Home is edited for navigation; add bottom padding for FAB + inset, check at 200% text and expanded width |
| 2 | Rename error assertive | DO | Make polite on Home (same file) |
| 3 | `TextStyle` at home_screen.dart:556 | DO | Move to theme style / `copyWith` |
| 4 | SubmitButton -> AppButton | DEFER | Login/Register not touched; own refactor job |
| 5 | Security LOW 1 stale-token replay | DO | Chat POST is non-idempotent: replay only after a refresh of the same session; otherwise pass the error through without replay and without ending the session. Test: logout/login race, POST not replayed on other account |
| 6 | Security LOW 2 relative imports | DO | Extend `dev_isolation_test` to match `import '...dev/...'`; negative control |
| 7 | Keyset paging for conversations | DEFER | Conversations list unchanged; messages use keyset from the start |
| 8 | Memoize grouped entries | DEFER | Perf-only, no user impact at current sizes |
| 9 | Recency header check | DEFER | Unclear scope; no new evidence |
| 10 | v2 loaded-text200 Home screenshot | DO | Needed anyway to show the FAB padding fix |
| 11 | OFL attribution rule in knowledge/ | DEFER | Improvement-cycle task, no code here |
| 12 | Privacy notes | DO | README "Pending before release": add conversation titles, message content, and processing by Google Gemini (data sent to a third party), to be covered in the privacy policy, Play Data Safety, App Privacy |
| 13 | Remove toast stub; UGC reporting/consent | DO stub; DEFER reporting | Record in README that AI-generated content needs in-app reporting/feedback and consent notice before release (Play AI-content policy); not built here |

## Acceptance criteria
1. V4 applies on a clean Postgres; `ddl-auto: validate` passes; deleting a conversation or user deletes its messages.
2. `POST /chat` with a mocked `AiProvider` returns 201 with user and assistant messages, both persisted, `conversation.updatedAt` moved.
3. First chat on a "New chat" conversation sets the title from the message (<= 100 code points, no control chars); a renamed conversation keeps its title.
4. `AiProvider` receives at most 20 messages (the latest, oldest dropped, first is user) in chronological order.
5. Provider failure (busy, error, timeout) returns 503 AI_PROVIDER_BUSY (with `Retry-After`) or 502 AI_PROVIDER_ERROR and writes no rows; a second attempt creates exactly one user message.
6. Gemini 429 maps to AI_PROVIDER_BUSY; 5xx is retried once with backoff (second attempt success returns the reply; two failures -> 502); 4xx and 429 are not retried.
7. `GET /messages` is keyset-paged, chronological within a page, no duplicates or gaps across pages while new messages arrive; bad `size`/`before` -> 400.
8. Foreign and unknown conversation ids give an identical 404 for GET and POST, and no rows change; no token -> 401.
9. Message content and the API key appear in no log line (positive presence check plus a sentinel negative control) and no error body.
10. The mobile app opens a chat from Home, shows every state above, sends, retries and pages upward; the toast stub is gone.
11. No `GEMINI_API_KEY` or Gemini host in `mobile/`; `.env` was not read; no test makes a real network call to Gemini.
12. Visual loop (`visual-review.md` §3A) with real emulator screenshots, light, dark and 200% text, for: empty, history skeleton, loaded, thinking, failed message with retry, keyboard open, paging skeleton, Home with FAB padding. The UI is not approved from Dart source alone; independent reviewer-ui >= 85, max 4 iterations then needs-human.
13. `cd backend && ./mvnw test` and `cd mobile && flutter analyze && flutter test` pass.

## Test strategy
Backend: unit (`ChatService`: window of 20, auto-title, failure writes nothing, ownership, no tx during provider call); `GeminiMapperTest` and `GeminiProviderTest` with JSON fixtures in `src/test/resources/gemini/` (success, multi-part, empty candidates, blockReason, 429 RESOURCE_EXHAUSTED, 500, malformed) using a local mock HTTP server (`MockRestServiceServer` or JDK `HttpServer`) with the retry/timeout assertions (short configured timeout); `@WebMvcTest` for both endpoints (validation, 401, 404, error shapes, `Retry-After`, no content in error bodies); Testcontainers flow (register -> create -> chat x N -> list pages -> second user gets 404 -> delete cascades) with `@MockBean AiProvider`; log capture over the whole flow including SQL/RestClient loggers with positive presence assert and negative control, and a no-key-in-logs check.
Mobile: repository/DTO/mapper tests; view-model tests (optimistic send, failure, retry, no duplicate, paging, one in flight); interceptor tests for carry-forward 5; widget tests for every state at default and 2.0 text scale with `tester.takeException()` null (overflow), reduced motion, semantics labels; router test for `/chat/:id`; relative-import isolation test with a negative control.

## Files expected to change
Backend: `db/migration/V4__messages.sql`, `common/error/ErrorCode.java` (+ handler for `AiProviderException`), new `message/` and `ai/` packages, `application.yml` (`voxa.gemini.base-url`, `chat-timeout`), conversation entity/repo (title + `touch`), tests and `src/test/resources/gemini/*.json`, `.env.example` comment, `README.md`.
Mobile: files named above, `app_router.dart`, `app_routes.dart`, `home_screen.dart`, `auth_interceptor.dart`, `api_endpoints.dart`, `api_error_codes.dart`, `design_specimen_screen.dart` (new bubble/composer specimens if used), tests, `evidence/` screenshots in the job folder.

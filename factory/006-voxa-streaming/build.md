## Implementation Summary (006 streaming chat, round 1)

### Files Changed
- Backend (`com.omar.voxa`):
  - `message/ChatStreamService`, `ChatStreamWorkers`, `ChatStreamProperties`, `MessageController` (`POST .../chat/stream`, SseEmitter).
  - `ChatService` (prepare/store split; `clientMessageId` replay); `Message`, `MessageRepository`, `dto/ChatRequest`; `V5__message_client_id.sql`.
  - `ai/AiProvider.stream`, `GeminiProvider` (WebClient `:streamGenerateContent?alt=sse`), `GeminiMapper.StreamChunk`, `DevFakeAiProvider` (chunks, dev-only `#fail`/`#busy`), `AiProviderBusyException` hint.
  - `SecurityConfig` (ASYNC/ERROR dispatch permitted), `GlobalExceptionHandler`/`ErrorResponse` (JSON always, `retryAfterSeconds`), `application.yml` (compression off, stream props, log pins).
- Mobile:
  - Data: `sse_parser`, `stream_error_body_interceptor` (first in the chain), `web_services.chatStream`, `chat_remote_data_source(_impl)`, `chat_request_dto`, `error_interceptor`, `app_exception`.
  - Domain: `chat_stream_event`, `chat_repo(_impl)`, `stream_message_use_case`, `core/util/client_message_id`, `providers.dart`.
  - Presentation: `chat_view_model` (ValueNotifier live text), `voice_view_model` (new send stops speech), `assistant_screen` (streaming bubble, caret, interrupted reply, countdown, scoped composer), `app_sizes.streamCaretWidth`.
- `README.md`: stage 6 Done, stream endpoint/proxy note, `CHAT_STREAM_*` env vars.

### Tests Added
- Backend:
  - `ChatStreamIntegrationTest` (10): MockMvc asyncDispatch full stream; identical 404 for foreign/unknown id; 400/401; busy/error/blank; mid-stream retry rule; idempotent replay; disconnect; stall deadline; Hikari pool=1 GET during a stream + delete mid-stream; saturation 503.
  - `GeminiProviderStreamTest` (19), `ChatStreamLoggingIntegrationTest` (real Tomcat + WebClient at TRACE, + negative control), `SseTestClient`.
  - Updated: `ChatServiceTest`, `MessageControllerTest`, `DevFakeAiProviderTest`, `SchemaMigrationIntegrationTest` (V5 partial unique index), `ChatLoggingIntegrationTest` hygiene.
- Mobile:
  - `sse_parser_test` (split chunks, CR/CRLF, UTF-8 split, error-body caps/timeout); `chat_stream_data_source_test` (delta/done/error, premature end, idle timeout, 404/503 JSON, 401 refresh+replay vs end session, cancel, no text in logs).
  - VM: partial kept, retry reuses id, BUSY hint, dispose cancels. Voice: TTS only after `done`, none on error, a new send stops speech.
  - `assistant_streaming_test` (13): growth, caret vs reduced motion, 50 deltas = 0 announcements then 1, 48 dp + tap-target guideline, countdown, Send hint, rebuild scope (debug counters), cancel on leave, overflow 320/1280 x1.0/x2.0.

### Implementation Notes
- Stream pool: 32 threads (`CHAT_STREAM_MAX_CONCURRENT`), no queue (SynchronousQueue, AbortPolicy) -> 503 `AI_PROVIDER_BUSY` + `retryAfterSeconds` 5. One timer thread for heartbeat (15 s `:keepalive`) and deadline (120 s). Neither is an `Executor` bean.
- Timeouts: idle = `GEMINI_CHAT_TIMEOUT` per chunk gap (`Flux.timeout`); deadline 120 s; SseEmitter timeout = deadline + 30 s. A send failure = disconnect (CAS state machine, no `done` after a failed write); the write tx runs on the stream worker, never on Netty.
- No DB connection held while streaming: read tx -> provider -> write tx. `{"error"}` chunks and non-STOP finish reasons map to `error`; CONTINUATION/MAX_TOKENS end normally. Deleted conversation mid-stream: no write, stream closes.
- Mobile: dio `ResponseType.stream` + hand-written parser + CancelToken. Stream error bodies are decoded to JSON before Auth/ErrorInterceptor. Refresh-and-replay only happens on an error status, i.e. before any byte. Turns end on the terminal event, not on stream close.
- Negative controls run: removing the ASYNC permit fails the asyncDispatch test; removing the coyote/codec/WebClient pins fails the log test (reply chunks and "Bearer" leaked).
- DESIGN_SYSTEM.md proposal (not edited): add `AppSizes.streamCaretWidth` (2 dp, primary, fades at `AppMotion.long`, hidden with reduced motion) and the "interrupted, not saved" reply state (partial bubble + error note + Discard/Retry).

### Acceptance Criteria Status
- ✓ AC1-13 backend (events, pre-stream JSON errors, context reuse, provider stream, persistence matrix, no held connection, timeouts, bounded pool, idempotency, Retry-After hint, logging + negative control, headers/no-store).
- ✓ AC14-21 mobile (stream repo, live bubble, composer pending hint + cancel on leave, TTS after done, interrupted reply, reduced motion, one announcement, rebuild scope + RepaintBoundary).
- ✓ AC22-23 visual: self-check done, see [evidence/README.md](evidence/README.md). Visual loop pending. ✓ AC24: suites below (230 -> 269 backend, 490 -> 531 mobile).

### Review shots
- `evidence/v1-assistant-streaming-light.jpg`, `evidence/v1-assistant-streaming-dark.jpg`, `evidence/v1-assistant-streaming-text200.jpg`
- `evidence/v1-assistant-interrupted-light.jpg`, `evidence/v1-assistant-interrupted-dark.jpg`, `evidence/v1-assistant-busy-light.jpg`

### Test output (tail)
Backend (docker JDK 21, after b979ab0; backend unchanged since): `Tests run: 269, Failures: 0, Errors: 0, Skipped: 0` / `BUILD SUCCESS`
Mobile (final): `Formatted 181 files (0 changed)` / `No issues found!` / `00:22 +531: All tests passed!`

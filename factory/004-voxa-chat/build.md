## Implementation Summary (004-voxa-chat, rounds 1-2)

### Files Changed
- Backend: `db/migration/V4__messages.sql`; `message/` (`Message`, `MessageRole`, `MessageType`, `MessageRules`, `MessageRepository`, `ChatService`, `MessageController`, `dto/`); `ai/` (`AiProvider`, `AiMessage`, `AiProperties`, `AiConfig`, `AiProviderException` + `Busy`/`Error`, `GeminiPersona`, `GeminiMapper`, `GeminiProvider`, `DevFakeAiProvider`); `ErrorCode` (+`AI_PROVIDER_BUSY` 503, `AI_PROVIDER_ERROR` 502), `GlobalExceptionHandler` (`Retry-After`, label-only WARN), `InvalidCursorException`, `ConversationRepository.touchAndAutoTitle` (one conditional UPDATE), `application.yml` (gemini base-url/timeouts; SQL-bind and HTTP wire loggers OFF), `.env.example`, `README.md`.
- Mobile: `domain/models/{message,message_page,chat_exchange}.dart`, `domain/repositories/chat_repo.dart`, use cases `get_messages`/`send_message`, `data/dto/{message,message_page,chat_request,chat_response}_dto.dart`, `data/mappers/message_mapper.dart`, `data_sources/chat_remote_data_source(_impl)`, `repositories/chat_repo_impl.dart`, `web_services.dart` (70 s receive timeout on chat), `api_endpoints.dart`, `api_error_codes.dart`, `di/providers.dart`, `validation/message_rules.dart`, `presentation/providers/chat_view_model.dart`, `presentation/screens/assistant_screen.dart`, `app_routes.dart`/`app_router.dart` (`/chat/:id`), `home_screen.dart`, `auth_interceptor.dart`, `app_toast.dart` (`polite` flag), `app_sizes.dart`, specimen toast text.

### Tests Added
- Backend: `GeminiMapperTest` (serialized request == docs fixture; success, multi-part, empty/blocked/SAFETY/BLOCKLIST/.../unknown finish), `GeminiProviderTest` (JDK HttpServer: key header only, 5xx retried once after >= 500 ms, two failures 502, 429 busy no retry + retryDelay/30 s default, 4xx no retry, timeout no retry, connection failure, unconfigured never calls out, key/prompt never logged), `ChatServiceTest` (no tx during provider call, failure writes nothing, 404 before provider, deleted mid-call, window 20, auto-title), `MessageControllerTest` (201 shape, validation incl. 4000 code points and control chars, 503 + Retry-After, 502, identical 404s, 401, paging params), `ChatFlowIntegrationTest` (Testcontainers: chat x16, rename kept, busy/error write nothing then exactly one user row, keyset pages with a message arriving mid-paging, foreign/unknown 404, cascade on conversation and user delete, DEBUG log capture with presence check + sentinels for content/reply/key), `SchemaMigrationIntegrationTest` (V4 checks, index, cascade), `DevFakeAiProviderTest`. Fixtures in `src/test/resources/gemini/` (README marks the constructed ones).
- Mobile: `chat_view_model_test` (optimistic send, one in flight, retry no duplicate, discard, keyset paging, paused paging error, gone), `assistant_screen_test` (empty prompts, skeleton, load error Retry, bubbles + semantics labels, sending/thinking, failure Retry, reduced-motion static dots, paging, gone pops, overflow 320/1280 x text 1.0/2.0 x light/dark, keyboard inset at 200%), `home_screen_test` (row opens `/chat/:id`, refresh on return, FAB clears last row at 200%), `auth_interceptor_test` (stale chat POST not replayed after re-login; replayed after same-session refresh), `dev_isolation_test` (relative imports + negative control), `app_router_test` (`/chat/:id` redirects).

### Implementation Notes
- Gemini shape follows `research/gemini-api.md` (cited in `GeminiMapper`/`GeminiProvider`); the "unverified" TODO is removed. Orchestrator decisions applied: header auth, camelCase `systemInstruction`, `generationConfig.maxOutputTokens` only (1000), `.env.example` model `gemini-3.8-flash`. Only HTTP 429 maps to BUSY (402 RESOURCE_EXHAUSTED = depleted credit -> 502, per docs "don't retry").
- Send = read-only tx (TransactionTemplate) -> provider call with no tx -> one write tx; the UPDATE runs first so a conversation deleted mid-call is a 404 with nothing written. Assistant reply truncated to 8000 code points (DB CHECK).
- Carry-forward done: 1 (FAB padding scales with text + inset), 2 (rename error polite), 3 (`TextStyle` -> `DefaultTextStyle...copyWith`), 5 (chat POST carries `sameSessionReplayOnly`; replay only if the sent token chains to the stored token via this interceptor's refreshes), 6, 12, 13 (README), 10 (Home at 200% captured).
- Tokens added to `AppSizes` (no direction change): `chatMaxWidth` 720, `bubbleMaxWidthFactor`, `thinkingDot`, `jumpToLatestThreshold`.

### Open items
- Visual loop PASSED at iteration 2 (89/100); defect -> image table in [`evidence/README.md`](evidence/README.md). #10 (disabled vs pending Send) was not changed (optional).
- `find.bySemanticsLabel('Loading messages')` did not match in tests (the `AppSkeleton` with that label is present); check the skeleton's semantics on device.
- Owner: confirm `GEMINI_CHAT_MODEL` before real use (research verified 2026-12-07); `retryDelay` parsing is best-effort (undocumented).

### Acceptance Criteria Status
- ✓ 1 V4 + validate + cascades (schema + flow tests) | ✓ 2 201, both persisted, updatedAt moves | ✓ 3 auto-title / rename kept
- ✓ 4 window <= 20, first user, chronological | ✓ 5 503/502, no rows, retry = one user row | ✓ 6 429/5xx/4xx retry rules
- ✓ 7 keyset paging, no gaps/dups, 400s | ✓ 8 identical 404, no row change, 401 | ✓ 9 no content/key in logs or bodies
- ✓ 10 app opens chat, states, send, retry, paging; toast stub gone (widget tests and on device)
- ✓ 11 no key/Gemini host in mobile; .env not read (passed to compose via `--env-file` only); no real Gemini calls
- ✓ 12 visual loop passed (iter 2, 89) | ✓ 13 both suites pass (below; mobile unchanged in round 2)

### Round 2 (security CHANGES)
- **MEDIUM, log coverage**: new `message/ChatLoggingIntegrationTest` (Testcontainers). It runs the real `GeminiProvider` + `RestClient` against a JDK `HttpServer` stub through `voxa.gemini.base-url`, with `org=TRACE`, `org.springframework=DEBUG` and `org.hibernate=TRACE`. Flow: success 201 + GET history, then 500 (retried) -> 400 = 502; the stub's error bodies echo the prompt. Order of checks: (1) it asserts the logs contain `insert into messages`, `Gemini attempt 1 failed`, `AI provider error: http_400` and `Completed 201`; (2) the content, reply and key sentinels are absent; (3) the stub saw the key 3x, header only; (4) the pinned loggers are disabled.
- Its first run found **two more leaks** the round-1 pins missed: `ResourceRegistryStandardImpl` at TRACE prints the pgjdbc statement with its values inlined, and `EntityPrinter` at DEBUG prints flushed entities. Pinned `org.hibernate.resource.jdbc: INFO` and `org.hibernate.internal.util.EntityPrinter: OFF`.
- **Negative control** (each pin removed alone; the test fails at the sentinel check; then restored):
  - `org.springframework.web.client` -> `DefaultRestClient: Writing [{"systemInstruction"...` with the content.
  - `org.hibernate.orm.jdbc.bind` -> `binding parameter (3:VARCHAR) <- [SENTINEL-USER...]`.
  - `org.hibernate.orm.jdbc.extract` -> 7 TRACE lines.
  - `org.postgresql` -> `QueryExecutorImpl` TRACE.
- **LOW**: pinned `org.hibernate.orm.jdbc.extract: OFF` and `org.postgresql: INFO`, both covered by the control above. `ChatService.autoTitle` strips all `\p{Cf}` except ZWNJ U+200C and ZWJ U+200D (bidi overrides/isolates, ZWSP, BOM, tag chars) and keeps ZWJ/ZWNJ. Tests: `autoTitleStripsBidiOverridesZeroWidthAndTagCharacters`, `autoTitleKeepsZwjAndZwnj`. Content itself is unchanged (owner's own data).
- **Deferred**: the per-user chat limit is stage 8 (`DAILY_LIMIT_REACHED`). Added to README "Pending before release".

### Test output
Mobile (round 1, 15:19; not changed in round 2): `dart format` 0 changed; `flutter analyze` No issues found!; `flutter test` `00:36 +398: All tests passed!`
Backend round 2 (`./mvnw -B test`, JDK 21 docker + Testcontainers, 15:37):
```
[INFO] Tests run: 2, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.message.ChatFlowIntegrationTest
[INFO] Tests run: 1, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.message.ChatLoggingIntegrationTest
[INFO] Tests run: 12, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.message.ChatServiceTest
[INFO] Tests run: 20, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.message.MessageControllerTest
[INFO] Tests run: 12, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.SchemaMigrationIntegrationTest
[INFO] Tests run: 230, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
```
Live stack (round 1, `docker compose -p voxa`, profiles `dev,dev-fake-ai`): register -> create -> 3x `POST /chat` = 201, `GET /messages` OK.

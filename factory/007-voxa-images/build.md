## Implementation Summary (job 007, rounds 1–2)

Commits on `factory/007-voxa-images`: 78e82d6 (backend), a2e68b9 + e905eb7 (mobile), 1e7b5dd (backend fix), 06703b2 (visual self-check fix).

### Files Changed
- **Backend** `ai/` AiProperties (api-version, image/intent model, image timeout/size/aspect), AiProvider + GeminiProvider (`generateImage`, `classifyIntent`), GeminiMapper, GeneratedImage, DevFakeAiProvider + `dev-fake-ai/canned-1..4.png`; `config/FeatureFlags`; `user/UsageController` (`GET /me/usage`); `storage/` StorageService + LocalDiskStorageService; `image/` Image, ImageFormat, ImageValidator, ImageRepository, ImageQueryService, ImageController (`GET /images`, `GET /images/{id}`), ImageFileCleanup; `message/` AssistController (`/image`, `/assist`, `/assist/stream`), AssistService, ImageTurnService, IntentClassifier, ChatService/ChatStreamService (producer hook, IMAGE context), Message; `conversation/` ConversationDeletedEvent; ErrorCode; `db/migration/V6__images.sql`; application.yml, docker-compose.yml, .env.example, README.
- **Mobile** domain (Message type/imageUrl, FeatureFlags, GalleryImage, ImageRepo, use cases, ChatStreamImagePending); data (usage/images endpoints + DTOs + mappers, `assistStream`, `data/images/` DioImageFileService + AppImageCacheManager); `core/di/providers.dart`; presentation (`feature_flags_view_model`, `gallery_view_model`, chat VM image phase, voice VM skips images, auth clears image cache, `images/image_bubble.dart`, `images/image_viewer.dart`, `screens/gallery_screen.dart`, assistant + home screens, `/gallery` route); `widgets/api_image.dart`; AppSizes tokens; pubspec (cached_network_image, flutter_cache_manager).

### Tests Added
- Backend: GeminiProviderImageTest (21), IntentClassifierTest (15), AssistServiceTest (11, incl. image stored before the outcome), ImageTurnServiceTest, ImageValidatorTest, LocalDiskStorageServiceTest, ImageFlowIntegrationTest, ImageFlagOff/NotConfigured/LoggingIntegrationTest, SchemaMigrationIntegrationTest (V1–V6, V5 data upgrade).
- Mobile: image_remote_data_source_impl_test, dio_image_file_service_test (bearer via interceptor, refresh, no foreign fetch), chat_stream tests (pending, foreign URL), image_providers_test (flags fail closed, ensureLoaded, logout/session-end cache clear, Gallery paging), chat_view_model_image_test, voice (no TTS for images), image_widgets_test + gallery_screen_test (states, viewer, hidden actions, overflow 320/1280 x1.0/x2.0 light/dark), image_log_capture_test (+ negative control), no_ai_provider_test.

### Acceptance Criteria Status
- ✓ 1–9 backend image path: flag default off (503 before any AI call), one image call + inline base64 decode, prompt rules as chat, bean wiring, magic bytes + 8 MiB before storing, StorageService (UUID keys, path-safe), owner-only `GET /images/{id}` (identical 404s, DB content type, nosniff, private immutable cache), keyset `GET /images`, cascade + file cleanup after commit.
- ✓ 10–14 `/assist`: flag off = chat path, no classification; structured enum on flash-lite; anything else → TEXT; label never stored/logged; image failures map like `/image`.
- ✓ 15 migration (**V6**, per orchestrator) · ✓ 16 `type`/`imageUrl` exposed · ✓ 17 60 s timeout, 5xx-only retry · ✓ 18 real-stack log capture · ✓ 19 dev-fake-ai · ✓ 20 safety/empty → 502.
- ✓ 21 flags after login, fail closed, retry on start/Gallery open · ✓ 22 one send path `/assist/stream` (typed + voice), image affordances only with flag on · ✓ 23 bubble (skeleton, cache via auth interceptor, failed state + retry, caption, semantics, no TTS) · ✓ 24 viewer · ✓ 25 Gallery states · ✓ 26 flag off: coming soon when empty, images stay viewable · ✓ 27 error copy · ✓ 28 "Creating your image", cancel-safe (server stores, retry replays) · ✓ 29 tests · ✓ 30 shots below · ✓ 31 DESIGN_SYSTEM.md untouched.

### Deviations / notes for reviewers
- Streamed variant is `POST /assist/stream` (same path + two `produces` is ambiguous for `Accept: */*`); `/assist` stays JSON.
- `images.message_id` added (Gallery prompt comes from the message, no copy). `GET /images` ignores the flag (AC26 over AC8 wording).
- Image auth: a flutter_cache_manager `FileService` over the app Dio instead of `httpHeaders`, so only AuthInterceptor touches tokens (refresh works, cache key has no token, only `/api/v1/images/{uuid}` is fetched).
- One client-side send failure seen once on device in round 1, not reproduced; round 2 adds type-only debug logging at every generic fallback.
- **Proposed DESIGN_SYSTEM.md additions (owner):** image bubble (assistant shape, square, ≤ 360 dp, caption bodyMedium/onSurfaceVariant max 3 lines, 1 dp outlineVariant edge); Gallery tile (radius md 12, max extent 200 dp, gap sm); viewer (always dark theme on black scrim, caption strip ≤ 20 % height); "Creating" placeholder (shimmer tile + still mark, hourglass with reduced motion).

### Round 2 (review-code CHANGES + notes from ui/ux/perf/security/visual iter-1)
Commits 5ae4913 (backend), cd41dca (mobile).
1. **AC28** `ChatStreamService.Sink.paid` + `ChatStreamWorkers.detached`: the image generate+store runs on a bounded paid-work pool (maxConcurrent, no queue, never interrupted); the stream thread only waits. Disconnect/deadline ends the wait, not the work; failures afterwards are logged by type. New `ImageStreamDisconnectIntegrationTest` (latched provider, real HTTP): disconnect and deadline mid-generation → one image row + file, replay with no second provider call.
2. **Deadlines** `voxa.chat.stream.image-deadline` 180 s (set when a turn becomes IMAGE; /assist/stream SSE timeout covers it), `voxa.gemini.intent-timeout` 10 s on its own client: worst case 10 + 60 + 0.5 + 60 ≈ 131 s. README env table updated. Retrying while the first generation still runs can still generate twice (no in-flight lock; stage 8 limits).
3–7. Hint "Ask or describe an image" (2 lines) · viewer Close/caption onSurface (~17:1), caption bodyLarge wraps, strip 25 % · skeleton tile in viewer and pending bubble, no spinners · bubble `cacheWidth` · "coming soon" was already full-opacity onSurfaceVariant (8.7:1), now test-guarded.
8. `ErrorReporting.genericFallback` (debug builds, cause type only) in ErrorInterceptor cancel/unknown, the chat stream body catch-all and both chat VM fallbacks.
9. Base64 over the MAX_IMAGE_BYTES bound → `image_too_large` before decoding; MIME decoder (no stripped copy).
Tests: backend +4 (2 integration, 2 provider), mobile +9 (widgets, Gallery contrast, interceptor logging).

### Visual evidence
On device, details and per-fix notes in [evidence/README.md](evidence/README.md). **Review shots:**
1. `v2-chat-image-dark-text200.jpg` 2. `v2-chat-creating-light.jpg` 3. `v2-viewer-light.jpg`
4. `v2-viewer-longprompt-dark-text200.jpg` 5. `v2-gallery-disabled-dark.jpg` 6. `v1-gallery-grid-dark.jpg`

### Test output (real, last lines, round 2)
```
backend (docker maven:3.9-eclipse-temurin-21, ./mvnw -B test)
[INFO] Results:
[INFO] Tests run: 345, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
[INFO] Total time:  02:32 min
mobile (dart format --set-exit-if-changed . && flutter analyze && flutter test)
Formatted 209 files (0 changed) in 0.76 seconds.
No issues found! (ran in 3.6s)
00:22 +618: All tests passed!
```

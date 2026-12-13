# 009 audit: docs/voxa-spec.md acceptance criteria and screens (AC 1-5)

## Spec acceptance criteria
| # | Criterion | Result | Evidence |
|---|---|---|---|
| 1 | `docker compose up` with only `.env` | PASS | Fresh `git clone` of this branch, `cp .env.example .env`, `docker compose -p voxa009 up -d --build` → postgres healthy, backend Up; `GET /api/v1/health` → `{"status":"UP","version":"0.1.0",...}`. Host note: 127.0.0.1:5432 is in a Windows-reserved port range here, so `POSTGRES_HOST_PORT=5541` was appended (the documented option); the stack was removed after the capture |
| 2 | App runs on the Android emulator against the local backend | PASS | Debug APK on Pixel 10 Pro Fold AVD: login, Home, Assistant, Gallery, viewer, Profile, delete dialog (`evidence/README.md`) |
| 3 | Works on the free tier with images off | PASS (fake AI) | No Gemini key on this host: chat, streaming and the busy path ran against `dev-fake-ai`. Images-off paths: `ImageFlagOffIntegrationTest`, `image_providers_test.dart`, gallery "coming soon" widget tests |
| 4 | No GEMINI_API_KEY in mobile code or history | PASS | `check-mobile-secrets.sh mobile` → OK; planted `AIzaSyD-planted…` in `mobile/lib/planted_key.dart` → exit 1 (file deleted, never committed). `git grep -E 'AIza[0-9A-Za-z_-]{20,}' $(git rev-list --all) -- mobile` (minus the in-app gate test) → 0. `git log --all -S GEMINI_API_KEY -- mobile` → none. `-S AIza` hits only patterns/docs and the fake `AIzaSyD-abcdef…` in `no_ai_provider_test.dart`; `-S generativelanguage -- mobile` only that test (9013038) |
| 5 | All endpoints in Swagger and openapi.yaml | PASS | `OpenApiSyncTest`: served `/v3/api-docs` equals `docs/openapi.yaml` (normalised), every `RequestMappingHandlerMapping` route documented, every `ErrorCode` in the enum, negative control (mutated copy fails) |
| 6 | All tests pass in CI | PASS locally | Full `./mvnw -B verify` and mobile gates green (build.md); CI on the pushed head is checked by the orchestrator |
| 7 | Clean code, comments on non-obvious logic | PASS | `flutter analyze --fatal-infos` clean; the reviewers judge the rest |

## Mobile screens
| # | Screen | Result | Evidence |
|---|---|---|---|
| 1 | Splash → Login or Home | PASS | `splash_screen_test.dart`, `app_router_test.dart`; on device after `pm clear` → Login |
| 2 | Login / Register (validation, loading, errors) | PASS | `login_screen_test.dart`, `register_screen_test.dart` (incl. overflow 320dp/tablet ×1.0/×2.0); v2-login-*-text200 |
| 3 | Home (refresh, swipe delete, FAB) | PASS | `home_screen_test.dart`, `conversations_view_model_test.dart`; v1-home-light/dark |
| 4 | Assistant (mic, streaming, images, TTS, text, errors, flag) | PASS | `assistant_screen_test.dart`, `assistant_streaming_test.dart`, `voice_controls_test.dart`, `chat_view_model*_test.dart`; v1-assistant-*, busy countdown on device |
| 5 | Gallery (grid, coming soon) | PASS | `gallery_screen_test.dart`, `image_widgets_test.dart`; v1-gallery-*, v1-viewer-dark |
| 6 | Profile (name, usage bars, logout) | PASS | `profile_screen_test.dart`, `usage_view_model_test.dart`; v1-profile-* |

## Test gap audit (AC 21-22)
| Area | Covered by |
|---|---|
| Repos: auth / conversations / chat | `data/repositories/auth_repo_impl_test.dart`, `conversation_repo_impl_test.dart` (new), `chat_repo_impl_test.dart` (new; real data source + Dio stack via a stub adapter) |
| Repos: usage / images | `data/data_sources/usage_remote_data_source_impl_test.dart`, `image_remote_data_source_impl_test.dart` (the repos are thin pass-throughs) |
| Providers: session / flags / usage | `providers/auth_state_notifier_test.dart` (new), `image_providers_test.dart`, `usage_view_model_test.dart` |
| Widgets | login, register, assistant (send, stream bubble, error+retry, image bubble, limit), gallery, profile: files above |
| Backend services | each service has a `*ServiceTest` or `*IntegrationTest` (list in `backend/src/test`); auth + chat flow with a mocked `AiProvider`: `ChatFlowIntegrationTest`; Gemini JSON fixtures incl. image and classification: `GeminiMapperTest`, `GeminiProviderImageTest`, `IntentClassifierTest` |

## Carry-forward (AC 15-17), file:line
- 15a timer thread: `ChatStreamWorkers.java:41` (io pool, bounded queue), heartbeat `tryLock` `ChatStreamService.java:525`; `ChatStreamWorkersTest`.
- 15b stale TOKEN_INVALID: `auth_interceptor_test.dart:152,293,320` (done in 003/008, verified).
- 15c terse: `docker-compose.yml:12`; `DuplicateEmailIntegrationTest` asserts no `DETAIL:` line, with a negative control.
- 15d `application.yml:137` coyote INFO. 15e `ChatLoggingIntegrationTest.java:104` `@AfterAll`.
- 16a `core/storage/cached_token_storage.dart` + test. 16b `logging/app_log_capture_test.dart`. 16c `assistant_screen.dart:122`.
- 17: countdown ink (`app_palette_contrast_test.dart`), caret word joiner, FAB padding, 48dp Retry/Discard, polite rename `home_screen.dart:210`, AppButton on Login/Register, memo `home_screen.dart:421`.
- New this job: usage-counter retention (`UsageService.deleteOldCounters`, `UsageRetentionIntegrationTest`), Hikari idle hygiene (`ConnectionHygieneIntegrationTest`), login throttle per source (V9, `AuthThrottleIntegrationTest`).

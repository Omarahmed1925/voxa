VERDICT: CHANGES

Tests: not rerun. build.md shows backend 341 and mobile 609 passing with a clean analyze, and nothing looked doubtful. Reviewed by reading the code and tests.

**RED - AC28 does not hold for a real client that leaves (`ChatStreamService.java:203-212`, `AssistService.java:78-96`)**
- `emitter.onError`, `onCompletion` and the failed heartbeat all call `cancel()`, which runs `task.cancel(true)`. That interrupts the stream thread while it is blocked in `generateImage`.
- `GeminiProvider.sleep` and the JDK `HttpClient` both turn that interrupt into `AiProviderErrorException`, so `imageTurnService.store(...)` never runs. The paid image is lost and nothing is stored.
- AssistService's javadoc and build.md both claim "a generated image is stored even when the client is gone". That only holds if the disconnect is noticed after `generate()` returns.
- The mobile `onCancel` closes the connection when the user leaves, so the case the spec describes is the one that fails. On return the user finds no image, and a retry regenerates it.
- `AssistServiceTest.streamedImageIsPendingThenStoredBeforeTheOutcomeIsAskedFor` calls the producer directly with a mock, so no real `Session` interrupt happens. `ImageFlowIntegrationTest` has no disconnect-during-generation case.
- Fix: for the IMAGE path, run `generate` + `store` so a client disconnect does not interrupt it. For example, run the image work on a separate non-interruptible task and have `cancel(...)` skip the interrupt once the `pending` event has gone out. The deadline and the SSE timeout must still stop it.
- Add an integration test: start `/assist/stream`, close the client during a slow fake image call, then check the image row exists and that a same-`clientMessageId` retry replays it.

**YELLOW - 120 s stream deadline vs worst-case image turn (`ChatStreamProperties.java:19`)**
- The worst case is real arithmetic but unlikely: classify 30 s + image 5xx at up to 60 s + 0.5 s backoff + retry 60 s is about 150 s. A timeout is not retried, so a timeout alone gives at most about 90 s.
- When the deadline hits, `deadlineReached` interrupts the thread and sends `AI_PROVIDER_ERROR`. This is the same interrupt path as above: a paid image is dropped, and the client sees "Couldn't create the image".
- Fix: give the assist producer its own deadline (at least classify + 2 x image + backoff + margin, about 170 s). Or cap the classification call at roughly 8-10 s, since it is a one-word answer. Document whichever you pick.
- The same 30 s `streamOpenTimeout` on the client covers the headers wait. That is fine while headers are flushed before classification, which `SseEmitter` does. Add a test with a slow classifier so this is checked.

**YELLOW - unexplained "Something went wrong" at 200% (not reproduced)**
- Server side is clean: the image is stored and the `done` payload parses (`MessageDto` / `toMessage` accept `IMAGE` with `/api/v1/images/<uuid>`).
- Dio's `receiveTimeout` (30 s) only covers the headers wait. `io_adapter.dart` (dio 5.11.1) does not apply it to the body, and the 45 s idle timeout is covered by the 15 s heartbeat. So these timeouts are not the cause.
- The exact text "Something went wrong. Please try again." comes only from `UnexpectedException`, meaning `DioExceptionType.unknown` or `cancel`, from `assistStream` (`ErrorInterceptor.map`), or from the VM fallbacks (`chat_view_model.dart` `onDone`/`onError`). The `on Object` catch in the data source gives "The connection was lost" instead.
- The likeliest candidate is a Dio `cancel` or `unknown` on the POST, for example an auth-refresh or replay path or a socket error that is not a `connectionError`. Nothing in the diff proves it.
- Fix (small, no sensitive data): in `_events` and the VM fallbacks, log only the exception type or `DioExceptionType` at debug level. Note that diagnostics are still missing in build.md. Not blocking by itself.

**YELLOW - `image_viewer`/`api_image.dart` `_Placeholder` (onDarkScrim)**
- It shows a bare `CircularProgressIndicator` as the loading state. The ui-system rule says skeletons, not page-level spinners. This is the viewer on black and the same image is usually cached, so low impact.
- Suggestion: use a dark-scrim skeleton, or note the exception.

**GREEN**
- Intent fallback to TEXT (`IntentClassifier` catches `RuntimeException`, case-insensitive exact match) and flag-off behaviour (`assist` and `assistStream` skip classification and use the chat path) match AC10-14.
- Flutter checklist: no `showSnackBar`, no `Duration(milliseconds:`, no `Curves.`, no `material.dart` imports in the diff.
- AC1-27 otherwise matched the code and the tests listed in build.md. The deviations (`V6`, `/assist/stream`, `images.message_id`) are reasonable and documented.

## Recommendation
Fix the interrupt on client disconnect (RED) with a real disconnect test, and set the assist deadline or classify cap. Add the diagnostics for the client failure.

VERDICT: PASS

Stage-1 scope only. I read the code, the specs and the real output in build.md. I did not rerun any build or test.

### Findings

**Backend: structure, naming, behaviour (all good)**
- The package layout is `com.omar.voxa.{config,health,common.error}`, organised by feature as the spec asks (swe-conventions: layered architecture, single responsibility).
- `HealthController` returns the `HealthResponse` record directly. It takes `Clock` and `voxa.version` by constructor injection and does not touch the DB (HealthController.java:27, 32, 42).
- `ClockConfig` supplies one `Clock` bean. Both the controller and `GlobalExceptionHandler` use it, and both slice tests pin it with a `@TestConfiguration`.
- Error shape:
  - `ErrorResponse(code, message, timestamp)` matches the spec.
  - `GlobalExceptionHandler` extends `ResponseEntityExceptionHandler` and replaces only the body in `handleExceptionInternal`. Spring MVC's correct statuses for 404, 405, 415 and the rest are kept, and the `Allow` header is preserved (GlobalExceptionHandler.java:61-72).
  - Messages are authored in the handler, never copied from exception text.
  - The 500 path logs the stack trace server-side and returns a generic message (GlobalExceptionHandler.java:53-59).
  - This follows "typed exceptions", "correct HTTP status codes" and "never leak internals".
- `SecurityConfig` uses a `SecurityFilterChain` bean with `TODO(stage 2)` at SecurityConfig.java:24. `UserDetailsServiceAutoConfiguration` is excluded with a comment explaining why (VoxaApplication.java:7-9).
- application.yml:
  - `DB_PASSWORD` and `JWT_SECRET` have no default.
  - The `server.error.include-*` settings stop internals leaking from errors that bypass the advice.
  - The comments explain why, not what.
- The Dockerfile is multi-stage with a cached dependency layer and a non-root runtime user.
- The compose file uses `${VAR:?msg}` for required variables and a healthcheck with `$$` escaping.

**Backend: tests (good)**
- `HealthControllerTest` is a `@WebMvcTest` with the real `SecurityConfig` imported and a fixed `Clock`. It asserts 200, JSON content type, status, version and time (HealthControllerTest.java:44-52).
- The extra test at HealthControllerTest.java:54-58 guards against `@project.version@` leaking through if resource filtering breaks.
- `GlobalExceptionHandlerTest` covers 404 shape, 405 with `Allow`, and a 500 through a test-only controller. The 500 test asserts the response contains no exception text, class name or stack frame (GlobalExceptionHandlerTest.java:74-84). No DB or network is needed.

**Mobile: layering and dependency direction (good)**
- `domain/` imports nothing from Flutter, Dio or Riverpod.
- `data/` imports `domain/` and `core/error`. Presentation reaches data only through `core/di/providers.dart`, which is the single wiring point (flutterSkill §2-§4, §12; swe-conventions: dependency injection).
- The use case has an `invoke()` method. The DTO has manual `fromJson` and a mapper extension, as specced.
- There are no empty folders, no counter-template leftovers and no dead code. The private view widgets stay inside `splash_screen.dart`. Route strings live only in `app_routes.dart`.

**Mobile: Riverpod, go_router, dio (good)**
- Auto-retry is disabled on the provider with `retry: (_, _) => null` and a comment saying why (splash_view_model.dart:30-32). The widget test asserts exactly one call after 5 s (splash_screen_test.dart:80-83).
- The router is a provider that disposes itself, so each `ProviderScope` and each test gets a fresh `GoRouter` (app_router.dart:6-18).
- `DioFactory` sets 20 s timeouts and `receiveDataWhenStatusError`. `ErrorInterceptor` comes first. `LogInterceptor` is added only when `kDebugMode` and logs no headers (dio_factory.dart:21-32).
- `ErrorInterceptor.map` switches exhaustively over `DioExceptionType`, so a Dio upgrade that adds a case fails the analyzer.
- Colors and text styles come from `Theme.of(context)`, and there are no inline hex values outside `AppTheme`.

**Mobile: tests (good)**
- The widget test wraps the real `VoxaApp` and overrides `healthRepoProvider` with a Completer-driven fake. It covers loading, success, error plus Retry, Retry then loading then success, and a non-`AppException` error (splash_screen_test.dart:50-124).
- The extra data-layer test uses a stub `HttpClientAdapter` and covers 404, 502 with a non-JSON body, refused connection, timeout and malformed bodies.

**CI (correct)**
- ci.yml has a `backend` job in the same Maven container image as the local build, with the `/root/.m2` cache path explained at ci.yml:26.
- It also has a `mobile` job pinned to Flutter 3.35.4, running pub get, format check, analyze, then test, in the order the spec gives.
- `permissions: contents: read` is set, no secrets are used, and actionlint reported 0 errors per build.md.

---

### Non-blocking suggestions

**🟡 Retry can leave the splash stuck on the spinner if a non-`AppException` is thrown**
- Location: splash_view_model.dart:13-21.
- `retry()` sets `AsyncLoading` and catches only `AppException`. Anything else, such as a `TypeError` or `FormatException` escaping the data layer, leaves `state` at `AsyncLoading` forever and surfaces as an unhandled async error from the `onRetry` callback.
- `build()` is handled differently: any error becomes `AsyncError`, and the screen maps non-`AppException` errors to a generic message (splash_screen.dart:49-52). The two paths are inconsistent, and the widget test for that case exercises only `build()`.
- The spec says the ViewModel catches only `AppException`, and the data source does guarantee that today, so this is not blocking. It is cheap to fix, for example `state = await AsyncValue.guard(_check)` guarded by `ref.mounted`, or a final `catch` that sets `AsyncError`. Add a retry-with-StateError test if you change it.

**🟢 Duplicated generic-error string**
- `'Something went wrong. Please try again.'` appears in splash_screen.dart:52 and as `ErrorInterceptor.unexpectedMessage` at error_interceptor.dart:13-14. Reuse one constant, or have the screen fall back to `UnexpectedException`'s message. The `presentation -> data` import is the only obstacle, so a constant in `core/error` would work.

**🟢 Repeated status-to-code and status-to-message chains in the exception handler**
- `codeFor` and `messageFor` (GlobalExceptionHandler.java:78-116) both branch on the same statuses. A small `Map<Integer, Entry>` or an enum would remove the duplication and make adding codes such as `DAILY_LIMIT_REACHED` in later stages cleaner.
- Every 400 maps to `VALIDATION_ERROR` (line 85). This includes type-mismatch and missing-parameter errors, which is arguably right. Revisit if clients need to tell them apart.

**🟢 `voxa.version` is injected with `@Value` in two places**
- Locations: HealthController.java:27 and OpenApiConfig.java:13.
- This is fine for now. A `@ConfigurationProperties("voxa")` record would give typed binding when the Gemini and JWT keys start being used in stages 2 and 4.

**🟢 Minor**
- `NetworkException` and `UnexpectedException` accept a `statusCode` they never use (app_exception.dart:25, 30). Harmless.
- The Retry handler (splash_screen.dart:37-38) fires `retry()` without awaiting it. `unawaited_futures` is satisfied because the lambda returns the future. If you fix the 🟡 item above, no change is needed here.

## Recommendation
Merge as is. The structure, layering, error handling, test quality and CI are solid for stage 1. Fix the `retry()` error-handling inconsistency at the start of stage 2, when auth adds more failure paths. The other items are optional cleanups.

Not verified by me: GitHub Actions has never run, since there is no remote (build.md acknowledges this). The 5/5 backend tests and 11/11 Flutter tests are taken from build.md's real output.

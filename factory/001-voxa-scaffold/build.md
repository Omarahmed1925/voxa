# Build 001 - Voxa Stage 1: Scaffold + Health Check (round 1)

Branch: `factory/001-voxa-scaffold`. Build date: 2026-12-05.

Commits (oldest first):
- `80a5c2e` Add .gitattributes (LF normalization) and .env.example
- `1372f87` Add Spring Boot 3.5 backend scaffold with health endpoint
- `3df0da7` Generate Flutter app template (unmodified `flutter create` output, so later diffs are reviewable)
- `6989cbe` Implement Flutter splash health check (Riverpod, go_router, dio)
- `7033835` Configure store baseline: app name, SDK levels, INTERNET, debug-only cleartext
- `33c77d9` Add docker compose stack and exported OpenAPI spec
- `d0733ba` Add GitHub Actions CI for backend and mobile
- `97df930` Add stage-1 README
- (this commit) build.md + emulator evidence

Test commands used (per spec §4.6; `npm test` does not apply to this repo):
- Backend: `MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W)/backend:/app" -v voxa-m2:/root/.m2 -w /app maven:3.9-eclipse-temurin-21 mvn -B verify`
- Mobile: `dart format --output=none --set-exit-if-changed lib test && flutter analyze && flutter test` in `mobile/`

## Implementation Summary

### Files Changed

Root
- `.gitattributes`: `* text=auto eol=lf`; `*.bat`/`*.cmd` kept CRLF; images, jars, and keystores marked binary.
- `.env.example`: placeholders only. `GEMINI_API_KEY=` is empty, model IDs are `TODO-confirm-current-model-id`, and `POSTGRES_HOST_PORT` is listed as optional (commented out).
- `docker-compose.yml`: `postgres:16-alpine` (pg_isready healthcheck, `pgdata` volume, `127.0.0.1:${POSTGRES_HOST_PORT:-5432}:5432`) and `backend` (build `./backend`, `depends_on: service_healthy`, `uploads:/app/uploads`, `8080:8080`). Required vars use `${VAR:?...}`.
- `README.md`: overview, stage table (1 Done, 2-9 Pending), prerequisites, setup, running the app, tests, env-var table.
- `docs/openapi.yaml`: exported from `/v3/api-docs.yaml` on the running backend (health + ErrorResponse only).
- `.github/workflows/ci.yml`: `backend` job (container `maven:3.9-eclipse-temurin-21`, `mvn -B verify`, `/root/.m2/repository` cache) and `mobile` job (`subosito/flutter-action@v2`, Flutter 3.35.4 stable, pub get, format check, analyze, test).
- `.gitignore`: unchanged. It already ignores `.env`, `.env.*` (except `.env.example`), `backend/target/`, and the Flutter build dirs.

Backend (`backend/`)
- `pom.xml`: Boot parent 3.5.16, Java 21, `com.omar:voxa-backend:0.1.0`. Starters: web, security, data-jpa, validation, webflux. Also flyway-core + flyway-database-postgresql, postgresql (runtime), springdoc 2.10.1, and spring-boot-starter-test + spring-security-test. No Lombok.
- `Dockerfile`: multi-stage. The build stage (`maven:3.9-eclipse-temurin-21`) copies the pom, runs `dependency:go-offline`, then `package -DskipTests`. The runtime stage is `eclipse-temurin:21-jre` with system user `voxa`, `/app/uploads` owned by `voxa`, `EXPOSE 8080`, and the spec's ENTRYPOINT.
- `.dockerignore`
- `VoxaApplication.java`: excludes `UserDetailsServiceAutoConfiguration` (AC6e).
- `config/SecurityConfig.java`: one `SecurityFilterChain`, permit-all, CSRF/httpBasic/formLogin disabled, STATELESS, `cors(withDefaults())`, `TODO(stage 2)` comment as specified.
- `config/OpenApiConfig.java`: title "Voxa API", version from `voxa.version`.
- `config/ClockConfig.java`: `Clock.systemUTC()`.
- `config/DevCorsConfig.java`: `@Profile("dev")`, CORS for `/api/**`.
- `health/HealthController.java`, `health/HealthResponse.java`
- `common/error/ErrorResponse.java`, `common/error/GlobalExceptionHandler.java`
- `resources/application.yml`: common/dev/prod documents (details below).
- `resources/db/migration/V1__baseline.sql`: comment only.
- Tests: `health/HealthControllerTest.java`, `common/error/GlobalExceptionHandlerTest.java`.

Mobile (`mobile/`, created with `flutter create --org com.omar --project-name voxa --platforms android,ios mobile`)
- `pubspec.yaml`: version `0.1.0+1`, `sdk: ^3.9.0`, dio / flutter_riverpod / go_router, dev flutter_lints ^6.0.0. `cupertino_icons` removed (unused).
- `analysis_options.yaml`: flutter_lints plus `always_use_package_imports`, `prefer_single_quotes`, `prefer_final_locals`, `prefer_const_constructors`, `unawaited_futures`.
- `lib/main.dart`, `lib/app.dart`
- `lib/core/config/app_config.dart`, `core/di/providers.dart`, `core/error/app_exception.dart`, `core/router/app_routes.dart`, `core/router/app_router.dart`, `core/theme/app_theme.dart`
- `lib/data/api/{api_endpoints,dio_factory,error_interceptor,web_services}.dart`, `data/dto/health_response_dto.dart`, `data/mappers/health_mapper.dart`, `data/data_sources/health_remote_data_source{,_impl}.dart`, `data/repositories/health_repo_impl.dart`
- `lib/domain/models/backend_health.dart`, `domain/repositories/health_repo.dart`, `domain/use_cases/check_backend_health_use_case.dart`
- `lib/presentation/providers/splash_view_model.dart`, `presentation/screens/splash_screen.dart`
- `test/presentation/splash_screen_test.dart`, `test/data/data_sources/health_remote_data_source_impl_test.dart`
- Deleted: `test/widget_test.dart` (counter template).
- `android/app/build.gradle.kts`: explicit `compileSdk = 36`, `minSdk = 24`, `targetSdk = 36`. The template's applicationId TODO is removed.
- `android/app/src/main/AndroidManifest.xml`: `INTERNET` permission, `android:label="Voxa"`.
- `android/app/src/debug/AndroidManifest.xml`: `<application android:usesCleartextTraffic="true"/>`.
- `ios/Runner/Info.plist`: `CFBundleName` set to `Voxa` (`CFBundleDisplayName` was already `Voxa`).
- `mobile/README.md`: template boilerplate replaced with a pointer to the root README.

Evidence: `factory/001-voxa-scaffold/evidence/*.jpg` (6 emulator screenshots, see AC3).

### Versions chosen and where they were confirmed (2026-12-05)

| Item | Chosen | Source / how confirmed |
|---|---|---|
| Spring Boot | **3.5.16** | Maven Central `spring-boot-starter-parent/maven-metadata.xml`: highest `3.x` (sorted). The overall latest is 4.2.0, which is excluded by spec (3.x only). |
| springdoc-openapi | **2.10.1** | Maven Central metadata (latest 2.x; 3.x targets Boot 4). The springdoc.org FAQ compatibility table now only lists Boot 4.x, so I checked the artifact itself: `springdoc-openapi-2.10.1.pom` has parent `spring-boot-starter-parent` **3.5.16**, an exact match. |
| Flyway | Boot-managed (Flyway 11.x line in Boot 3.5) + `flyway-database-postgresql` | Runtime log: Flyway validated/applied V1 against PostgreSQL 16.16. |
| Java | 21 | `maven:3.9-eclipse-temurin-21` for build/test; `eclipse-temurin:21-jre` runtime. |
| Postgres | `postgres:16-alpine` (server reported 16.16) | Flyway startup log. |
| Flutter | **3.35.4 / Dart 3.9.2 (installed, not upgraded)** | `flutter --version`. **Newer stable exists:** `releases_windows.json` lists stable **3.50.2 / Dart 3.14.2** (2026-12-04). I did not upgrade (needs human approval per spec). CI is pinned to 3.35.4 to match. |
| flutter_riverpod | **3.3.2** | `flutter pub add`. pub.dev latest is 3.5.0, which requires Dart ^3.12, so it can't resolve on Dart 3.9.2. |
| go_router | **17.2.3** | `flutter pub add`. pub.dev latest 18.1.5 requires Dart ^3.12 / Flutter >=3.44. |
| dio | **5.11.1** | pub.dev latest. |
| flutter_lints | **6.0.0** | pub.dev latest (template shipped 5.0.0; upgraded). |
| Android targetSdk | **36** | https://developer.android.com/google/play/requirements/target-sdk, fetched 2026-12-05: "Starting August 31 2026: New apps and app updates must target Android 16 (API level 36) or higher". Platform android-36 is installed (`flutter doctor -v`). |
| Android compileSdk | 36 | >= targetSdk; also Flutter 3.35.4's `FlutterExtension.compileSdkVersion`. |
| Android minSdk | **24** | Flutter 3.35.4 `packages/flutter_tools/gradle/src/main/kotlin/FlutterExtension.kt`: `minSdkVersion: Int = 24`. |
| iOS deployment target | **13.0** | Template sets `IPHONEOS_DEPLOYMENT_TARGET = 13.0` in all 3 project-level configs (Debug/Release/Profile); `AppFrameworkInfo.plist` `MinimumOSVersion` 13.0 = Flutter 3.35.4's minimum. There is no Podfile yet (no plugins with pods). |
| GitHub Actions | checkout@v7, cache@v6, subosito/flutter-action@v2 | GitHub API `releases/latest`: checkout v7.0.1, cache v6.1.0, flutter-action v2.23.0. |
| actionlint | 1.7.12 | `rhysd/actionlint:latest -version`. |
| Gemini model IDs | **not set (TODO placeholders kept)** | https://ai.google.dev/gemini-api/docs/models fetched. The static page lists many IDs, but I could not confidently confirm which are current, GA, and free-tier text vs image models from the fetched content. Per spec §4.4, I kept `TODO-confirm-current-model-id` and am flagging it here. Stage 1 never calls Gemini; resolve in stage 4. |

### Tests Added

Backend: 5 tests, all `@WebMvcTest`, no DB, no network.
- `HealthControllerTest` (`@WebMvcTest(controllers = HealthController.class)` + `@Import(SecurityConfig.class)`, fixed `Clock` via `@TestConfiguration`):
  - ✓ 200, JSON content type, `$.status == "UP"`, `$.version ==` configured `voxa.version`, `$.time == "2026-12-05T21:30:00.123Z"` (the fixed clock)
  - ✓ configured version is pom-filtered (`\d+\.\d+\.\d+.*`, never `@project.version@`)
- `GlobalExceptionHandlerTest` (test-only `ThrowingController`, real `SecurityConfig`, fixed clock):
  - ✓ `GET /api/v1/does-not-exist` gives 404 `{code:"NOT_FOUND", message:"Resource not found.", timestamp:<fixed>}`
  - ✓ `POST` to a GET-only endpoint gives 405 `METHOD_NOT_ALLOWED` with an `Allow: GET` header
  - ✓ unexpected exception gives 500 `INTERNAL_ERROR`, generic message; body has no exception text, class name, or stack frame

Real output (last run, after the final backend change):
```
[INFO] Tests run: 3, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 8.314 s -- in com.omar.voxa.common.error.GlobalExceptionHandlerTest
[INFO] Tests run: 2, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 0.913 s -- in com.omar.voxa.health.HealthControllerTest
[INFO] Tests run: 5, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
```
The Initializr `contextLoads` test never existed: the project was hand-written, not generated, so no `@SpringBootTest` needs Postgres.

Mobile: 11 tests, no network.
- `test/presentation/splash_screen_test.dart`: real `VoxaApp` (router + theme) in a `ProviderScope` with `healthRepoProvider.overrideWithValue(FakeHealthRepo)`. The fake returns a `Completer` per call, so each state is observed explicitly.
  - ✓ loading (`CircularProgressIndicator` + "Connecting…"), then `Backend connected · v0.1.0` (U+00B7); "Voxa" visible throughout
  - ✓ error: "Can't reach the backend" + the AppException message + `FilledButton` "Retry"; no "Exception" text; after 5 s still exactly 1 call (auto-retry is off)
  - ✓ tap Retry: 2nd call, loading indicator shown, error gone, then the success text appears and Retry is gone
  - ✓ non-`AppException` error (StateError) shows the generic message; raw text and type are never shown
- `test/data/data_sources/health_remote_data_source_impl_test.dart`: real `Dio` + `ErrorInterceptor` + `WebServices` + `HealthRemoteDataSourceImpl`, with a stub `HttpClientAdapter`:
  - ✓ valid body maps to `BackendHealth` (time parsed as UTC)
  - ✓ missing fields: `ServerException.invalidResponse`
  - ✓ non-object JSON (`[1, 2]`): `ServerException`
  - ✓ 404 backend error body: `ServerException("Resource not found.", 404)`
  - ✓ 502 non-JSON body: generic server message, statusCode 502
  - ✓ connection refused: `NetworkException` (friendly message)
  - ✓ receive timeout: `NetworkException`

Real output:
```
$ dart format --output=none --set-exit-if-changed lib test
Formatted 24 files (0 changed) in 0.46 seconds.        (exit 0)
$ flutter analyze
No issues found! (ran in 1.7s)
$ flutter test
00:01 +11: All tests passed!
```

### End-to-end evidence (spec §6.2)

1. `mvn -B verify`: BUILD SUCCESS, 5/5 (above).
2. Missing `.env` (AC1e), run before `.env` existed:
```
$ docker compose config
error while interpolating services.backend.environment.DB_NAME: required variable POSTGRES_DB is missing a value: POSTGRES_DB is not set - copy .env.example to .env
... (same for DB_PASSWORD, DB_USERNAME, JWT_SECRET, postgres POSTGRES_DB/PASSWORD/USER)
exit=1
```
3. `cp .env.example .env && docker compose up -d --build`, **unchanged .env first**. Images built and containers were created, but on this host Postgres failed to start:
```
Error response from daemon: ports are not available: exposing port TCP 127.0.0.1:5432 -> 127.0.0.1:0: listen tcp4 127.0.0.1:5432: bind: An attempt was made to access a socket in a way forbidden by its access permissions.
```
Cause: this host has a native Windows `postgres.exe` service (PID 8524) listening on `0.0.0.0:5432`. That's an environment conflict, not a compose defect. Fix: I made the host port overridable (`${POSTGRES_HOST_PORT:-5432}`, documented in `.env.example` and the README) and appended `POSTGRES_HOST_PORT=5433` to the local, git-ignored `.env`. Every value copied from `.env.example` stayed unchanged. On a machine without a local Postgres, the unchanged file works as-is, but **that exact zero-edit path was not demonstrated on this host**.
```
$ docker compose ps
NAME              IMAGE                 ... STATUS                    PORTS
voxa-backend-1    sha256:4233196e...    ... Up 6 seconds              0.0.0.0:8080->8080/tcp, [::]:8080->8080/tcp
voxa-postgres-1   postgres:16-alpine    ... Up 12 seconds (healthy)   127.0.0.1:5433->5432/tcp
```
4. HTTP checks:
```
$ curl -i localhost:8080/api/v1/health
HTTP/1.1 200
Content-Type: application/json
{"status":"UP","version":"0.1.0","time":"2026-12-05T20:49:16.465293325Z"}

$ curl -i localhost:8080/api/v1/does-not-exist
HTTP/1.1 404
Content-Type: application/json
{"code":"NOT_FOUND","message":"Resource not found.","timestamp":"2026-12-05T20:49:16.509739064Z"}

$ curl -I localhost:8080/swagger-ui.html
HTTP/1.1 302
Location: /swagger-ui/index.html
$ curl -sL -o /dev/null -w "%{http_code} %{content_type} %{url_effective}\n" localhost:8080/swagger-ui.html
200 text/html http://localhost:8080/swagger-ui/index.html

$ curl -s localhost:8080/v3/api-docs | grep -o '"/api/v1/health"'
"/api/v1/health"
```
The `/v3/api-docs` path `/api/v1/health` documents `200` with `$ref: HealthResponse` (status, version, time as `date-time`) and `500` with `ErrorResponse`. `docs/openapi.yaml` was diffed against the live `/v3/api-docs.yaml` after the last backend rebuild: in sync.

Extra checks:
```
$ curl -si -X POST localhost:8080/api/v1/health
HTTP/1.1 405
Allow: GET
{"code":"METHOD_NOT_ALLOWED","message":"Method POST is not supported for this endpoint.","timestamp":"2026-12-05T20:49:26.635677890Z"}
$ curl -si -X OPTIONS localhost:8080/api/v1/health -H "Origin: http://localhost:3000" -H "Access-Control-Request-Method: GET"
HTTP/1.1 200
Access-Control-Allow-Origin: http://localhost:3000        (dev profile CORS)
$ docker compose exec backend sh -c 'id; ls -ld /app/uploads'
uid=999(voxa) gid=999(voxa) groups=999(voxa)
drwxr-xr-x 2 voxa voxa 4096 Dec  5 20:43 /app/uploads
$ docker inspect voxa-backend-1 (mounts)
voxa_uploads -> /app/uploads
```
5. Flyway (AC1d):
```
o.f.core.internal.command.DbMigrate : Migrating schema "public" to version "1 - baseline"
o.f.core.internal.command.DbMigrate : Successfully applied 1 migration to schema "public", now at version v1
$ docker compose exec postgres psql -U voxa -d voxa -c "select version, description, success from flyway_schema_history"
 version | description | success
---------+-------------+---------
 1       | baseline    | t
```
6. AC6e and log hygiene:
```
$ docker compose logs backend | grep -i "generated security password"     (no output, exit 1)
$ docker compose logs backend | grep -cE "change-me-local-only|change-me-to-a-long-random-string"
0
$ docker compose logs backend | grep -cE " WARN | ERROR "     (after making springdoc enablement explicit)
0
```
7. Mobile pipeline: format / analyze / test as above. `flutter build apk --debug` gave `✓ Built build\app\outputs\flutter-apk\app-debug.apk`.
8. `docker compose down` run at the end (volumes `voxa_pgdata`, `voxa_uploads` kept).

### Implementation Notes

- **Exception handler extends `ResponseEntityExceptionHandler`.** The spec lists specific handlers. Extending the base class covers all of them (NoResourceFound/NoHandlerFound gives 404, MethodNotSupported gives 405, MethodArgumentNotValid/HttpMessageNotReadable give 400 `VALIDATION_ERROR`), and every other built-in MVC exception (415, 406, missing params, ...) keeps its correct status instead of falling into the 500 catch-all. Only the body is replaced, via `handleExceptionInternal`. Explicit handlers cover `ConstraintViolationException` (400) and `Exception` (500, logged server-side with the stack trace, generic message to the client). Messages are always authored in the handler, never copied from exception text. Codes for other statuses are the `HttpStatus` enum name (e.g. `UNSUPPORTED_MEDIA_TYPE`), still UPPER_SNAKE.
- **`server.error.include-stacktrace: never`, `include-message: never`** so errors that bypass the advice (e.g. thrown inside a filter) can't leak internals through Boot's `/error`.
- **springdoc `override-with-generic-response: false`.** Otherwise every advice handler gets attached to every operation (health would advertise 400/405 it can't produce). Health explicitly declares 200 (HealthResponse) and 500 (ErrorResponse), which also puts `ErrorResponse` into the spec. `springdoc.api-docs.enabled` and `swagger-ui.enabled` are set to `true` explicitly in all profiles (spec: "Swagger stays enabled for now"). This records the decision and removes springdoc's two startup WARNs.
- **AC6e in tests too:** `@WebMvcTest` imports `UserDetailsServiceAutoConfiguration` regardless of the app-class exclude, so both slice tests add `excludeAutoConfiguration = UserDetailsServiceAutoConfiguration.class`. Test logs also contain no generated password.
- **`GEMINI_API_KEY` default.** Spec §4.2 says the Gemini properties come from env "with **empty** defaults"; §6d says no default for any secret. Reconciled as `${GEMINI_API_KEY:}`: an empty default is "no key", not a secret value. `DB_PASSWORD` (dev and prod) and `JWT_SECRET` have no default at all. Nothing binds the JWT/Gemini properties yet, so they are never resolved or logged in stage 1.
- **Compose `POSTGRES_HOST_PORT` (addition).** Needed on this host (see e2e step 3). Default 5432 keeps spec behaviour; Postgres stays bound to 127.0.0.1.
- **Riverpod auto-retry disabled on the provider**, not on `ProviderScope`: `AsyncNotifierProvider(SplashViewModel.new, retry: (_, _) => null)`. Confirmed in riverpod 3.3.2 source (`element.dart` `triggerRetry`: a `null` duration means no timer and a plain `AsyncError`). Putting it on the provider means tests and any future `ProviderScope` inherit it. The widget test asserts a single call after 5 s.
- **Loading on Retry:** in riverpod 3.3.2, `state = AsyncLoading()` keeps the previous error (`copyWithPrevious(isRefresh: false)`), so the screen calls `.when(skipLoadingOnRefresh: false, skipLoadingOnReload: false, ...)` to always show the spinner. Covered by widget test (iii) and emulator screenshot 5.
- **Error flow:** `ErrorInterceptor` maps `DioException` to `AppException` into `err.error`. `HealthRemoteDataSourceImpl` unwraps it (falling back to `ErrorInterceptor.map` if needed), so the repo, use case, and ViewModel only see `AppException`. The ViewModel's `retry()` catches only `AppException`. The screen shows `AppException.message` or a generic text, never `toString()`. `transformTimeout` (new in dio 5.11) is mapped to `NetworkException` alongside the other timeouts.
- **Data-layer helper:** the spec wants no files beyond §3, so the unwrap lives in the single data-source method rather than a new `core/` helper file. Extract it in stage 2 when there are several endpoints.
- **`ServerException.invalidResponse()`** named const constructor replaces a duplicated "unexpected response" string between `WebServices` (non-map body) and the mapper (missing fields).
- **Debug `LogInterceptor` logs bodies but not headers** (`requestHeader: false, responseHeader: false`), so stage-2 Bearer tokens can't land in debug logs (security.md "Never log tokens").
- **Router as a provider** (`appRouterProvider`), not a global, so each `ProviderScope` (each test) gets a fresh `GoRouter`, disposed with the scope.
- **No `contextLoads` test to delete:** the backend was written by hand rather than via Initializr.
- **Dockerfile `COPY --from=build /app/target/voxa-backend-*.jar`:** Boot's repackage renames the plain jar to `.jar.original`, so the glob matches exactly one file.
- **`database.md` "Migrations are reversible":** N/A for an empty baseline; Flyway Community has no undo. Revisit in stage 2.
- **Android merged manifests** (verified, not just source): the release merge (`:app:processReleaseMainManifest`) has `INTERNET`, no `usesCleartextTraffic`, minSdk 24, targetSdk 36, label Voxa. The debug APK (`aapt2 dump`) has `usesCleartextTraffic=true`, `package com.omar.voxa`, `versionName 0.1.0`, `compileSdkVersion 36`, and `targetSdkVersion 36`. Both also contain `com.omar.voxa.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. AndroidX core adds this app-private, signature-level permission automatically; it is not user-facing and needs no declaration in Play.
- **Line endings:** `flutter create` on Windows wrote CRLF; `.gitattributes` stores everything as LF in the repo (`git ls-files --eol` shows `i/lf`).

### AC3 emulator run (spec §6.3)

Device: AVD `Pixel_10_Pro_Fold` (`sdk_gphone16k_x86_64`, API 37), inner display (SurfaceFlinger id 4619827259835644672). The first launch via `flutter emulators --launch` hung "offline" on a quick-boot snapshot. A cold boot (`emulator -avd Pixel_10_Pro_Fold -no-snapshot-load -no-boot-anim`) booted in 31 s. I installed the debug APK from step 7 with `adb install -r` and launched it with `adb shell am start -n com.omar.voxa/.MainActivity` (a standalone debug APK, not `flutter run`). The app used the default `API_BASE_URL` `http://10.0.2.2:8080`.

| # | Step | Evidence |
|---|---|---|
| 1 | Backend up, app launched | `evidence/1-connected.jpg`: "Voxa", check icon, `Backend connected · v0.1.0` |
| 2 | `docker compose stop backend` (host curl gives `000`), `am force-stop` + relaunch | `evidence/2-error-backend-stopped.jpg`: "Can't reach the backend" / "Can't reach the server. Check that the backend is running." / Retry |
| 3 | `docker compose start backend` (host health 200), tap Retry (bounds `[939,1310][1137,1427]` from `uiautomator dump`) | `evidence/3-connected-after-retry.jpg`: success text; app PID 5446 before and after (no restart) |
| 4 | To make the loading state observable: `docker compose pause backend` (TCP accepted, no response), relaunch | `evidence/4-error-backend-paused-timeout.jpg`: after the 20 s receive timeout, "The server took too long to respond. Please try again." + Retry |
| 5 | Tap Retry while still paused | `evidence/5-retry-loading.jpg`: spinner + "Connecting…", "Voxa" still shown |
| 6 | `docker compose unpause backend` | `evidence/6-connected-after-retry.jpg`: `Backend connected · v0.1.0`; app PID 5872 before the tap and after (no restart) |

Not verified on a device: dark theme rendering (it follows `ThemeMode.system`; the emulator was in light mode). iOS build/run is out of scope (Windows host).

### Acceptance Criteria Status

| AC | Status | Evidence / reason |
|---|---|---|
| 1a compose up with only `.env` | **PASS (with host caveat)** | Stack starts and becomes healthy with no steps other than `.env`. On this host, the unchanged `.env.example` hit a 5432 conflict with a native Postgres service; resolved with the new optional `POSTGRES_HOST_PORT=5433` in the local `.env`. The zero-edit path on a clean machine was not run here. |
| 1b postgres:16, pg_isready, named volume | PASS | compose file; `docker compose ps` shows `(healthy)`; volume `voxa_pgdata` |
| 1c depends_on healthy, uploads volume, 8080 | PASS | compose file; Docker logs show "Waiting / Healthy" before backend start; mount `voxa_uploads -> /app/uploads`; `0.0.0.0:8080->8080` |
| 1d Flyway V1 applied | PASS | log "Successfully applied 1 migration ... v1"; `1 \| baseline \| t` |
| 1e missing `.env` fails fast | PASS | `docker compose config` exit 1 with "... is not set - copy .env.example to .env" |
| 2a health 200 JSON shape | PASS | curl output above |
| 2b Swagger UI + api-docs | PASS | `/swagger-ui.html` 302 to `/swagger-ui/index.html` (200 text/html); api-docs has `/api/v1/health` with 200 schema |
| 2c 404 error shape, no stack traces | PASS | curl 404 body; 500 test asserts no internals; `include-stacktrace: never` |
| 3a Splash shows `Backend connected · v0.1.0` | PASS | `evidence/1-connected.jpg` |
| 3b error + Retry when backend stopped | PASS | `evidence/2-error-backend-stopped.jpg`, `evidence/4-error-backend-paused-timeout.jpg` |
| 3c Retry shows loading then success, no restart | PASS | `evidence/5-retry-loading.jpg`, `evidence/6-connected-after-retry.jpg`, `evidence/3-connected-after-retry.jpg`; same PID before/after |
| 4a HealthControllerTest | PASS | 2/2 |
| 4b 404 WebMvcTest | PASS | GlobalExceptionHandlerTest 3/3 (404, 405, 500) |
| 4c Flutter splash widget test with provider override | PASS | 4/4 widget tests (+7 data-layer tests), 11/11 total |
| 4d no DB/network in tests; template tests removed | PASS | only `@WebMvcTest` slices; Flutter uses a fake repo and stub adapter; `widget_test.dart` deleted; no `contextLoads` was ever created |
| 5a `flutter analyze` clean | PASS | "No issues found!" |
| 5b `dart format` check | PASS | exit 0, 0 changed |
| 5c `mvn -B verify` in temurin-21 image | PASS | BUILD SUCCESS, 5/5 |
| 5d CI workflow | **PASS locally / workflow UNVERIFIED on GitHub** | Every CI command was run locally (5a-5c + `flutter test`). `actionlint` 1.7.12: 0 errors. **GitHub Actions run pending first push** (no git remote). |
| 6a `.env` ignored, placeholders only | PASS | `git check-ignore .env` prints `.env`; `GEMINI_API_KEY=` empty; `.env` not tracked |
| 6b no AIza keys in tree or history | PASS | both greps returned nothing (exit 1) |
| 6c no gemini in `mobile/lib` | PASS | `grep -ri gemini mobile/lib` returned nothing |
| 6d no secret defaults in application.yml | PASS | `${DB_PASSWORD}` (dev and prod), `${JWT_SECRET}` without defaults; `${GEMINI_API_KEY:}` is an empty default (see notes) |
| 6e no generated security password | PASS | grep of backend logs returned nothing; also absent from test logs |
| 7 store baseline | PASS (baseline items) | see below |

AC7 store baseline (checked now):
| Item | Value | Status |
|---|---|---|
| Android applicationId / namespace | `com.omar.voxa` / `com.omar.voxa` | PASS |
| iOS bundle id | `com.omar.voxa` in Runner Debug/Release/Profile (RunnerTests: `com.omar.voxa.RunnerTests`) | PASS |
| App name | Android `android:label="Voxa"`; iOS `CFBundleDisplayName` and `CFBundleName` = `Voxa` | PASS |
| minSdk | 24 (explicit; = Flutter 3.35.4 default minimum) | PASS |
| targetSdk / compileSdk | 36 / 36 (explicit; Play requirement API 36 from Aug 31 2026, source above; platform android-36 installed) | PASS |
| iOS deployment target | 13.0 in all 3 `IPHONEOS_DEPLOYMENT_TARGET` entries; no Podfile exists | PASS |
| Permissions | Android: `INTERNET` only (plus AndroidX's auto-added app-private `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`); iOS: no usage-description keys | PASS |
| Cleartext | debug manifest only; release merged manifest has none; no ATS exception in Info.plist | PASS |

Pending (later stages, not CHANGES): microphone permission + rationale (stage 5); privacy policy, Data Safety, App Privacy, PrivacyInfo.xcprivacy (before release); in-app account deletion and sign-in policy (stage 2+); content rating / UGC-AI policy (4/7); store listing and screenshots (9); release signing (the template release build still signs with debug keys; out of scope); billing N/A.

### Deferred / not done / needs human

- **Flutter SDK upgrade:** stable 3.50.2 (Dart 3.14.2) is available; the project uses installed 3.35.4. The latest flutter_riverpod (3.5.0) and go_router (18.x) need Dart ^3.12. A human should decide whether to upgrade the SDK (and bump the CI pin) before stage 2.
- **Gemini model IDs:** left as `TODO-confirm-current-model-id` (see versions table). Confirm in stage 4.
- **Zero-edit `.env` on this host:** blocked by the local Postgres service on 5432; see AC1a.
- **GitHub Actions:** never executed (no remote). Linted only.
- **Not run:** iOS build (Windows host, out of scope); dark-theme visual check on device; `flutter run` hot-reload session (the standalone debug APK was used instead).
- **Android licenses:** `flutter doctor` reports "Some Android licenses not accepted". It did not block `assembleDebug` here. A human may want to run `flutter doctor --android-licenses`.

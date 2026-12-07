# Spec 001: Voxa Stage 1 - Scaffold + Health Check

Source of scope: `factory/001-voxa-scaffold/request.md` (authoritative). Background: `docs/voxa-spec.md` (build-order **step 1 only**). Flutter conventions: `flutterSkill.md` (repo root; the `.claude/skills/flutter/SKILL.md` copy is a truncated stub). Use Riverpod in place of Cubit, per flutterSkill.md §12.

## 1. User Story

As the Voxa developer, I want a running monorepo skeleton: a Spring Boot backend with Postgres in Docker, a Flutter app that calls the backend's health endpoint, and CI. Then every later stage (auth, chat, voice, ...) can be built as a vertical slice on a base that is already working and tested.

## 2. Acceptance Criteria

Each numbered criterion matches the request's criterion with the same number. The sub-criteria make each one testable.

**AC1 - `docker compose up` with only `.env`**
- 1a. On a clean checkout, `cp .env.example .env && docker compose up -d --build` starts `postgres` and `backend` with no other steps. The values in `.env.example` work unchanged for local dev.
- 1b. `postgres` uses image `postgres:16` (or `postgres:16-alpine`), has a `pg_isready` healthcheck, and stores data in a named volume.
- 1c. `backend` has `depends_on: postgres: condition: service_healthy`, mounts a named `uploads` volume at `/app/uploads`, and publishes `8080:8080`.
- 1d. Backend logs show that Flyway applied `V1`. `select version, success from flyway_schema_history` returns `1 | t`.
- 1e. If `.env` is missing, compose fails fast with a clear message. Use `${VAR:?message}` for the required vars.

**AC2 - Health endpoint + Swagger**
- 2a. `GET http://localhost:8080/api/v1/health` returns `200`, `Content-Type: application/json`, body `{"status":"UP","version":"<pom version>","time":"<ISO-8601 UTC instant>"}`. Example: `{"status":"UP","version":"0.1.0","time":"2026-12-05T21:30:00.123Z"}`.
- 2b. `GET /swagger-ui.html` serves Swagger UI. `GET /v3/api-docs` contains the path `/api/v1/health` with a documented `200` response schema.
- 2c. An unknown path, e.g. `GET /api/v1/does-not-exist`, returns `404` with body `{"code":"NOT_FOUND","message":"...","timestamp":"<ISO-8601>"}`. A stack trace never appears in any error body.

**AC3 - Flutter app on the Android emulator**
- 3a. With the backend running, the app launches into the Splash screen and shows exactly `Backend connected · v<version>`. The `·` is U+00B7.
- 3b. After `docker compose stop backend`, relaunching or retrying shows a clear, human-readable error (no raw exception text) and a `Retry` button.
- 3c. After `docker compose start backend`, tapping `Retry` shows a loading indicator and then the success text, with no app restart.
- 3d. How to report: see §6.3. If no emulator is available, mark AC3 **UNVERIFIED - needs human** in build.md. Never mark it as passed without evidence.

**AC4 - Tests**
- 4a. Backend: `HealthControllerTest` (`@WebMvcTest(HealthController.class)`) asserts 200, JSON content type, `$.status == "UP"`, `$.version` equals the configured version, and `$.time` equals the ISO string of an injected fixed `Clock`.
- 4b. Backend: one `@WebMvcTest` asserts the AC2c 404 error shape (`code`, `message`, `timestamp`).
- 4c. Flutter: `test/presentation/splash_screen_test.dart` is a widget test with the API faked through a Riverpod provider override (no real network). It covers (i) the success state text, (ii) the error state message + `Retry`, and (iii) tapping `Retry` after the fake starts succeeding shows the success text.
- 4d. No stage-1 test needs a database or the network. Delete the Initializr `contextLoads` `@SpringBootTest` (it would need Postgres) and the Flutter counter `widget_test.dart`.

**AC5 - Analyzer clean, CI passes**
- 5a. `flutter analyze` in `mobile/` reports `No issues found!`
- 5b. `dart format --output=none --set-exit-if-changed lib test` exits 0.
- 5c. Backend `mvn -B verify` passes in `maven:3.9-eclipse-temurin-21`.
- 5d. `.github/workflows/ci.yml` runs 5a, 5b, 5c, and `flutter test`. The repo has **no git remote**, so no GitHub run can happen yet. The builder runs every CI command locally and lints the workflow file (e.g. `docker run --rm -v "$PWD":/repo -w /repo rhysd/actionlint:latest`). build.md must say "GitHub Actions run pending first push".

**AC6 - No secrets**
- 6a. `.env` is git-ignored: `git check-ignore .env` prints `.env`. `.env.example` holds placeholders only, and `GEMINI_API_KEY=` is empty.
- 6b. `git grep -nE "AIza[0-9A-Za-z_-]{20,}"` and `git log -p | grep -E "AIza[0-9A-Za-z_-]{20,}"` return nothing.
- 6c. `grep -ri gemini mobile/lib` returns nothing. The app never knows about the AI provider.
- 6d. `application.yml` has no default value for any secret: `DB_PASSWORD`, `JWT_SECRET`, `GEMINI_API_KEY`.
- 6e. No Spring Security "generated security password" line in the startup logs. Exclude `UserDetailsServiceAutoConfiguration` or define no-op user details.

**AC7 - Store-compliance baseline** (see §9). Check only the stage-1 baseline. Everything else is **pending**, not CHANGES.

## 3. File / Folder Layout to Create

```
/ (repo root)
├── .env.example
├── .gitattributes                 # `* text=auto eol=lf` (Windows host; keeps Dockerfile/yml/sh LF)
├── .gitignore                     # exists - keep; add entries only if needed
├── docker-compose.yml
├── README.md
├── .github/workflows/ci.yml
├── docs/
│   ├── voxa-spec.md               # exists - do not edit
│   └── openapi.yaml               # exported from /v3/api-docs.yaml; health + ErrorResponse only
├── backend/
│   ├── pom.xml
│   ├── Dockerfile
│   ├── .dockerignore              # target/, .idea/, *.iml
│   └── src/
│       ├── main/java/com/omar/voxa/
│       │   ├── VoxaApplication.java
│       │   ├── config/
│       │   │   ├── SecurityConfig.java      # permit-all chain, TODO(stage 2)
│       │   │   ├── OpenApiConfig.java       # API title "Voxa API", version from app version
│       │   │   ├── ClockConfig.java         # @Bean Clock systemUTC()
│       │   │   └── DevCorsConfig.java       # @Profile("dev") CORS for /api/**
│       │   ├── health/
│       │   │   ├── HealthController.java
│       │   │   └── HealthResponse.java      # record(String status, String version, Instant time)
│       │   └── common/error/
│       │       ├── ErrorResponse.java       # record(String code, String message, Instant timestamp)
│       │       └── GlobalExceptionHandler.java
│       ├── main/resources/
│       │   ├── application.yml
│       │   └── db/migration/V1__baseline.sql
│       └── test/java/com/omar/voxa/
│           ├── health/HealthControllerTest.java
│           └── common/error/GlobalExceptionHandlerTest.java
└── mobile/                         # `flutter create --org com.omar --project-name voxa --platforms android,ios mobile`
    ├── pubspec.yaml
    ├── analysis_options.yaml       # flutter_lints (template); stricter rules optional
    ├── android/...                 # see §4.3 and §9
    ├── ios/...
    ├── lib/
    │   ├── main.dart               # ProviderScope + VoxaApp
    │   ├── app.dart                # MaterialApp.router, light/dark themes, ThemeMode.system
    │   ├── core/
    │   │   ├── config/app_config.dart        # API_BASE_URL dart-define
    │   │   ├── di/providers.dart             # Dio, WebServices, data source, repo, use case providers
    │   │   ├── error/app_exception.dart      # sealed AppException: Server/Network/Unexpected
    │   │   ├── router/app_routes.dart        # route path constants
    │   │   ├── router/app_router.dart        # GoRouter (single route: splash)
    │   │   └── theme/app_theme.dart          # the one theme file: seed color, light + dark M3 themes
    │   ├── data/
    │   │   ├── api/api_endpoints.dart        # health = '/api/v1/health'
    │   │   ├── api/dio_factory.dart          # BaseOptions, interceptors (error-mapping, debug-only logger)
    │   │   ├── api/error_interceptor.dart    # DioException -> AppException
    │   │   ├── api/web_services.dart         # hand-written thin Dio wrapper (no Retrofit in stage 1)
    │   │   ├── dto/health_response_dto.dart  # manual fromJson (no build_runner in stage 1)
    │   │   ├── mappers/health_mapper.dart    # extension HealthResponseDto.toBackendHealth()
    │   │   ├── data_sources/health_remote_data_source.dart       # abstract
    │   │   ├── data_sources/health_remote_data_source_impl.dart
    │   │   └── repositories/health_repo_impl.dart
    │   ├── domain/
    │   │   ├── models/backend_health.dart            # status, version, time (plain class)
    │   │   ├── repositories/health_repo.dart         # abstract
    │   │   └── use_cases/check_backend_health_use_case.dart  # invoke()
    │   └── presentation/
    │       ├── providers/splash_view_model.dart      # AsyncNotifier<BackendHealth>
    │       └── screens/splash_screen.dart            # loading / success / error+Retry
    └── test/presentation/splash_screen_test.dart
```

Layout rules:
- Top-level `data / domain / presentation` follows voxa-spec. Layer responsibilities and dependency direction follow flutterSkill.md §2–§4. Domain imports nothing from Flutter, Dio, or Riverpod.
- No empty folders and no placeholder files (flutterSkill §2.7). Create `presentation/widgets/` only when a widget is reused (not in this stage). The error and success views are private widgets inside `splash_screen.dart`.
- Riverpod providers replace GetIt (flutterSkill §12). Never construct impls by hand outside `core/di/providers.dart`.

## 4. Technical Decisions

### 4.1 Toolchain and versions (builder confirms current values from official sources and records them in build.md)
| Item | Decision |
|---|---|
| Java | 21 (`<java.version>21</java.version>`). Build and test with `docker run --rm -v "$PWD/backend":/app -w /app maven:3.9-eclipse-temurin-21 mvn -B verify`. Do **not** use the host JDK 17 / Maven 4 rc. Optionally mount a named volume at `/root/.m2` to cache dependencies. |
| Spring Boot | Latest **3.x** GA (not 4.x). Confirm from start.spring.io or Maven Central. Use `spring-boot-starter-parent`. |
| springdoc | `springdoc-openapi-starter-webmvc-ui`, the 2.x release compatible with the chosen Boot version (check springdoc's compatibility table). |
| Flyway | Boot-managed `flyway-core` **plus** `flyway-database-postgresql`. Flyway 10+ needs this module for Postgres. |
| Flutter | Installed 3.35.4 / Dart 3.9.2 is the baseline. Check whether a newer stable exists (docs.flutter.dev release notes). Do **not** upgrade the host SDK without human approval. Pin CI to the same version used locally. `environment: sdk: ^3.9.0`. |
| Mobile packages | `flutter_riverpod`, `go_router`, `dio`: latest stable, added via `flutter pub add`. Dev: `flutter_lints` (template). No `build_runner`, Retrofit, json_serializable, or GetIt in this stage. Add a mocking lib only if provider overrides are not enough. |
| Postgres | 16 |

Backend dependencies (request §Scope): `web`, `security`, `data-jpa`, `validation`, `flyway-core` + `flyway-database-postgresql`, `postgresql` (runtime), springdoc, `webflux` (for the later WebClient; Spring MVC remains the server because `web` is present), `spring-boot-starter-test`, `spring-security-test`. Lombok is not used; records are enough.

### 4.2 Backend
- **Package / coordinates**: groupId `com.omar`, artifactId `voxa-backend`, version `0.1.0`, base package `com.omar.voxa`. Organize by feature (`health`, `common.error`, `config`).
- **Health**: `HealthController` maps `GET /api/v1/health`. It returns `HealthResponse("UP", version, Instant.now(clock))`. It does not touch the DB, so it stays a cheap liveness check. `version` comes from the property `voxa.version: '@project.version@'`, which the Boot parent filters in from the pom. Jackson writes `Instant` as ISO-8601 (Boot default: `write-dates-as-timestamps=false`; keep it). Annotate with `@Tag`/`@Operation`.
- **Error shape**: `ErrorResponse(code, message, timestamp)`. `GlobalExceptionHandler` (`@RestControllerAdvice`) handles:
  - `NoResourceFoundException` / `NoHandlerFoundException` → 404 `NOT_FOUND`
  - `HttpRequestMethodNotSupportedException` → 405 `METHOD_NOT_ALLOWED`
  - `MethodArgumentNotValidException`, `ConstraintViolationException`, `HttpMessageNotReadableException` → 400 `VALIDATION_ERROR` (ready for stage 2)
  - `Exception` → 500 `INTERNAL_ERROR` with a generic message. The full error is logged server-side and never returned.
  - Codes are UPPER_SNAKE strings, matching voxa-spec codes such as `DAILY_LIMIT_REACHED`.
- **Security**: `SecurityConfig` defines one `SecurityFilterChain` bean (not `WebSecurityConfigurerAdapter`): `anyRequest().permitAll()`, CSRF disabled (stateless JSON API, no cookies), `SessionCreationPolicy.STATELESS`, `httpBasic`/`formLogin` disabled. It carries a `// TODO(stage 2): replace permit-all with JWT authentication; keep /api/v1/health, /api/v1/auth/**, Swagger public.` comment. No generated password is logged (AC6e).
- **Config / profiles** (`application.yml`, multi-document):
  - Common section:
    - `spring.profiles.active: ${SPRING_PROFILES_ACTIVE:dev}`
    - `server.port: ${SERVER_PORT:8080}`
    - `spring.jpa.open-in-view: false`
    - `spring.jpa.hibernate.ddl-auto: validate`
    - `spring.flyway.enabled: true`
    - `voxa.version`
    - `voxa.gemini.{api-key,chat-model,image-model}` from env with **empty** defaults
    - `voxa.image-generation-enabled: ${IMAGE_GENERATION_ENABLED:false}`
    - `voxa.storage.uploads-dir: ${UPLOADS_DIR:./uploads}`
    - `springdoc.swagger-ui.path: /swagger-ui.html`
  - Stage 1 only binds the Gemini/JWT keys; no bean uses them yet. They must never be logged.
  - `dev`: datasource `jdbc:postgresql://${DB_HOST:localhost}:${DB_PORT:5432}/${DB_NAME:voxa}`, `${DB_USERNAME:voxa}`, `${DB_PASSWORD}` (**no default**). CORS on `/api/**` for all origins via `DevCorsConfig`.
  - `prod`: datasource from `DB_HOST`, `DB_PORT`, `DB_NAME`, `DB_USERNAME`, and `DB_PASSWORD`, all with **no defaults** (fail fast). No CORS. Swagger stays enabled for now. Revisit in a later stage.
- **Flyway**: `V1__baseline.sql` contains only a comment ("Stage 1 baseline - domain tables arrive in stage 2+"). It must apply successfully (AC1d). Later stages add `V2__...`. Never edit an applied migration.
- **Dockerfile** (multi-stage):
  - Build stage: `maven:3.9-eclipse-temurin-21`. Copy `pom.xml` first, run `mvn -B dependency:go-offline` (layer cache), then copy `src`, then `mvn -B package -DskipTests` (tests run in CI and the local verify).
  - Runtime stage: `eclipse-temurin:21-jre`, a non-root user, `/app/uploads` owned by that user, `EXPOSE 8080`, `ENTRYPOINT ["java","-jar","/app/app.jar"]`.

### 4.3 Mobile
- **IDs / name**: Android `applicationId` and `namespace` are `com.omar.voxa`. The iOS bundle id is `com.omar.voxa`. The display name is `Voxa`: Android `android:label`, iOS `CFBundleDisplayName` and `CFBundleName`. Version `0.1.0+1`. Remove the counter template.
- **Base URL**: `const String.fromEnvironment('API_BASE_URL', defaultValue: 'http://10.0.2.2:8080')` in `core/config/app_config.dart`. Run with `flutter run --dart-define=API_BASE_URL=http://<host>:8080` for other targets.
- **Dio**:
  - `BaseOptions` with baseUrl, 20 s connect and receive timeouts (flutterSkill §8), and `receiveDataWhenStatusError: true`.
  - Interceptor order: error-mapping, then `LogInterceptor` **only when `kDebugMode`**.
  - No auth interceptor in stage 1 (stage 2).
- **Errors**: `ErrorInterceptor` maps `DioException` to `AppException`:
  - connection error or timeout → `NetworkException` (friendly message such as "Can't reach the server. Check that the backend is running.")
  - bad response → `ServerException`, using the backend `message` field when present and falling back to a generic text otherwise, plus the status code
  - anything else → `UnexpectedException`
  - The data source impl unwraps these. The ViewModel catches only `AppException` (flutterSkill §8, Errors).
- **ViewModel**: `SplashViewModel extends AsyncNotifier<BackendHealth>`. `build()` calls `CheckBackendHealthUseCase.invoke()`. `retry()` sets `AsyncLoading` and re-invokes the use case. The screen uses `ref.watch` and `.when(loading/data/error)`. Riverpod 3.x retries failed providers automatically. If the chosen version does that, **disable auto-retry** (e.g. `retry: (_, __) => null` on `ProviderScope` or on the provider; confirm the API in the Riverpod docs) so the error state stays put and Retry is user-driven.
- **Splash UI**:
  - App name `Voxa` stays on screen in every state.
  - Loading: progress indicator + "Connecting…"
  - Success: `Backend connected · v{version}`
  - Error: title "Can't reach the backend", the `AppException.message`, and a `FilledButton` labelled `Retry`.
  - Never show raw exception text or a stack trace.
  - Colors and text styles come from the theme (`Theme.of(context)`), not inline hex values.
- **Theme**: `core/theme/app_theme.dart` exposes `AppTheme.light` and `AppTheme.dark` built from `ColorScheme.fromSeed(seedColor: <one seed constant>, brightness: ...)` with Material 3. `app.dart` uses `themeMode: ThemeMode.system`.
- **Routing**: `go_router` with `AppRoutes.splash = '/'` as the only route. Route strings appear only in `app_routes.dart`.
- **Android manifests**:
  - `src/main/AndroidManifest.xml` declares `android.permission.INTERNET`. Release builds need it; the Flutter template only adds it to debug/profile. Main must **not** set `usesCleartextTraffic`.
  - `src/debug/AndroidManifest.xml` adds `android:usesCleartextTraffic="true"` on `<application>`.
  - The profile manifest gets no cleartext.
- **iOS**: Do not add any ATS exception (`NSAllowsArbitraryLoads`). Running on an iOS simulator against plain HTTP is out of scope for this stage.

### 4.4 Env vars (`.env.example`; README shows the same table)
| Var | `.env.example` value | Used by | Notes |
|---|---|---|---|
| `POSTGRES_DB` | `voxa` | postgres, backend (`DB_NAME`) | |
| `POSTGRES_USER` | `voxa` | postgres, backend (`DB_USERNAME`) | |
| `POSTGRES_PASSWORD` | `change-me-local-only` | postgres, backend (`DB_PASSWORD`) | placeholder; works locally as-is |
| `SPRING_PROFILES_ACTIVE` | `dev` | backend | `prod` for deployments |
| `JWT_SECRET` | `change-me-to-a-long-random-string` | backend | not used until stage 2 |
| `GEMINI_API_KEY` | *(empty)* | backend | never committed; get one from Google AI Studio |
| `GEMINI_CHAT_MODEL` | `TODO-confirm-current-model-id` | backend | see note below |
| `GEMINI_IMAGE_MODEL` | `TODO-confirm-current-model-id` | backend | see note below |
| `IMAGE_GENERATION_ENABLED` | `false` | backend | needs billing; off on the free tier |

`docker-compose.yml` maps these to the backend's `DB_HOST=postgres`, `DB_PORT=5432`, `DB_NAME`, `DB_USERNAME`, `DB_PASSWORD`, and `UPLOADS_DIR=/app/uploads`. Required vars use `${VAR:?...}`. Publish Postgres on `127.0.0.1:5432:5432` only, so a backend run with `mvn spring-boot:run` can reach it without exposing the DB on the LAN.

**Gemini model defaults**: do not invent model IDs. The builder checks the current model list at https://ai.google.dev/gemini-api/docs/models. If the builder can confirm a free-tier text model and an image-capable model, those IDs go in `.env.example`, with the date checked in a comment. Otherwise keep the `TODO-confirm-current-model-id` placeholders and flag them in build.md. Stage 1 never calls Gemini.

### 4.5 CI (`.github/workflows/ci.yml`)
- Triggers: `push` and `pull_request`.
- Job `backend`: `container: maven:3.9-eclipse-temurin-21` (same image as local), `working-directory: backend`, `mvn -B verify`, cache `~/.m2`.
- Job `mobile`: `subosito/flutter-action@v2` with `flutter-version` pinned to the local version and `channel: stable`, `working-directory: mobile`. Steps: `flutter pub get`, then `dart format --output=none --set-exit-if-changed lib test`, then `flutter analyze`, then `flutter test`.
- No secrets are needed for either job.

### 4.6 Repo-convention note
`CLAUDE.md` lists Node/TypeScript with `npm test`, and `builder.md` says to run `npm test`. Neither applies to Voxa. For this job the test commands are the Docker `mvn -B verify` and `flutter test`/`flutter analyze`. The builder records them in build.md.

## 5. README contents
- Overview (two or three sentences on what Voxa is, and that the AI key lives only on the server)
- Stage status table: 1 Done, 2–9 Pending, with the names from the voxa-spec build order
- Prerequisites: Docker, Flutter, and optionally JDK 21
- Setup: `cp .env.example .env` → `docker compose up -d --build` → `curl localhost:8080/api/v1/health` → Swagger URL
- Running the app: emulator command, plus `--dart-define=API_BASE_URL=...` for a physical device
- Running tests: the Docker Maven command, plus `flutter test`
- Env vars table (§4.4)
- The full README (architecture diagram, Gemini key guide, security decisions) is stage 9.

## 6. Test Strategy

### 6.1 Automated
- **Backend**: `HealthControllerTest`:
  - `@WebMvcTest(HealthController.class)` + `@Import(SecurityConfig.class)`, so the real permit-all chain is exercised
  - a `@TestConfiguration` supplies a fixed `Clock`
  - covers AC4a
- **Backend**: `GlobalExceptionHandlerTest` (`@WebMvcTest`): 404 shape (AC4b). Recommended extra: a 500 case through a test-only controller, asserting a generic message and no stack trace.
- **Mobile**: `splash_screen_test.dart`:
  - wraps `VoxaApp` (or the splash screen within a `MaterialApp` + theme) in a `ProviderScope` that overrides the use case or repo provider with a fake
  - covers success, error, and Retry→success (AC4c)
- **Recommended, not required**: a unit test for `HealthResponseDto` JSON parsing + mapper, and an `ErrorInterceptor` mapping test using a stub `HttpClientAdapter`.

### 6.2 Local end-to-end (builder runs and pastes the output into build.md)
1. `docker run --rm -v "$PWD/backend":/app -w /app maven:3.9-eclipse-temurin-21 mvn -B verify`. On Git Bash, prefix the command with `MSYS_NO_PATHCONV=1` if path mangling breaks the mount.
2. `cp .env.example .env && docker compose up -d --build`, then `docker compose ps` (both services up, postgres healthy).
3. `curl -i localhost:8080/api/v1/health`, `curl -i localhost:8080/api/v1/does-not-exist`, `curl -s localhost:8080/v3/api-docs | grep /api/v1/health`, `curl -I localhost:8080/swagger-ui.html`.
4. `docker compose exec postgres psql -U voxa -d voxa -c "select version, success from flyway_schema_history"`.
5. `docker compose logs backend | grep -i "generated security password"` must return nothing.
6. In `mobile/`: `flutter pub get && dart format --output=none --set-exit-if-changed lib test && flutter analyze && flutter test && flutter build apk --debug`.
7. Run the AC6 grep checks and `git check-ignore .env`. Lint the workflow with actionlint (AC5d).
8. `docker compose down` (keep volumes), or `down -v` to reset.

### 6.3 AC3 emulator check
- Check availability with `flutter emulators` and `flutter devices`.
- **If an emulator is available**:
  - Run `flutter run -d <emulator-id>` with the backend up.
  - Capture a screenshot of each state with `adb exec-out screencap -p > factory/001-voxa-scaffold/evidence/<state>.jpg`. The states are: connected, error after `docker compose stop backend`, and connected again after `docker compose start backend` + Retry.
  - Mark AC3a–c PASS with the evidence paths.
- **If none is available**: mark AC3 `UNVERIFIED - needs human` in build.md. Give the exact manual steps above for the human, and list the substitute evidence (widget tests AC4c, successful `flutter build apk --debug`, host `curl` of the health endpoint). Do not claim a pass.

## 7. Out of Scope (stages 2–9 of the voxa-spec build order)
2. Auth: register/login/refresh/logout, JWT, BCrypt, `flutter_secure_storage`, auth interceptor, Login/Register screens, users/refresh_tokens tables
3. Conversations CRUD + Home screen
4. Gemini chat (`AiProvider`/`GeminiProvider`), Assistant screen
5. Voice: `speech_to_text`, `flutter_tts`, microphone permissions
6. SSE streaming chat
7. Image generation, `StorageService`, `/images/{id}`, `/assist`, Gallery
8. Rate limiting, `usage_counters`, `/me/usage`, Profile screen
9. Testcontainers integration tests, full README (Mermaid diagram, Gemini key guide, security decisions), screenshots, polish

Also out of scope:
- iOS build or run verification (Windows host)
- release signing
- store listings
- app icons and splash assets beyond the template
- Actuator
- HTTPS/TLS termination

## 8. Applicable Knowledge Rules
The knowledge files were written from memory, and their "verified 2026-12-05" dates are **not** real verification. Cite the rules, but confirm any concrete numbers from official sources.

| Rule | Applies to |
|---|---|
| `swe-conventions.md`: Layered architecture; Dependency Injection; Single Responsibility | backend packages by feature; mobile layers; providers as DI |
| `swe-conventions.md`: Never commit secrets | AC6 |
| `swe-conventions.md`: HTTP status codes are correct; Never silently swallow exceptions; Typed exceptions | GlobalExceptionHandler, AppException |
| `swe-conventions.md`: README current and accurate; comments explain *why* | README, TODO(stage 2) comment |
| `swe-conventions.md`: Mock external dependencies | WebMvcTest without DB; widget test with provider overrides |
| `swe-conventions.md`: "API responses consistent (`data`/`error` fields)" | **Overridden** by voxa-spec's `{code,message,timestamp}` error shape and plain DTO success bodies. The orchestrator owns spec authority. |
| `security.md`: Never commit secrets; Never log tokens/keys/credentials | `.env` ignored, no secret defaults, no generated-password log, Gemini keys bound but never logged |
| `security.md`: HTTPS for all endpoints | Cleartext **debug-only** on Android; prod TLS is deferred (documented as pending) |
| `security.md`: Keep dependencies up to date | latest Boot 3.x / package versions, confirmed at build time |
| `database.md`: Every schema change is a migration | Flyway V1 baseline; `ddl-auto: validate` |
| `database.md`: "Migrations are reversible" | Flyway Community has no undo. Note as N/A for an empty baseline; revisit in stage 2. |
| `backend-performance.md`: Connection pooling; connection timeouts | Boot's default HikariCP. No tuning in stage 1. |
| `flutter-conventions.md` + `flutterSkill.md` §2–§4, §8 (Errors), §11–§12, §15, §17 | layering, use case with `invoke()`, ViewModel = AsyncNotifier, loading/error/success states, theme tokens, naming suffixes |
| `flutter-conventions.md`: "Cubit as ViewModel", "BlocBuilder/BlocListener" | **Replaced** by Riverpod equivalents (flutterSkill §12) |
| `store-google-play.md`: Target/Minimum API level; Request only necessary permissions | §9 |
| `store-app-store.md`: Permissions only when needed | §9 (no iOS permissions in stage 1) |

## 9. Store-Compliance Baseline

**Checked now** (the store-compliance reviewer may return CHANGES only for these):
| Item | Expected |
|---|---|
| Android `applicationId` / `namespace` | `com.omar.voxa` |
| iOS bundle identifier | `com.omar.voxa` (Runner target, all build configs) |
| App name | `Voxa` (Android label, iOS display name) |
| Android `minSdk` | Explicit integer in `android/app/build.gradle(.kts)`, ≥ the installed Flutter's default minimum. Record the value in build.md. |
| Android `targetSdk` | Explicit integer meeting the **current** Google Play target-API requirement. The builder confirms it at https://developer.android.com/google/play/requirements/target-sdk and records the source and date. The "34" in `store-google-play.md` is not authoritative. `compileSdk` ≥ `targetSdk`. The SDK platform must be installed. |
| iOS deployment target | Set explicitly and consistently in `Runner.xcodeproj` (`IPHONEOS_DEPLOYMENT_TARGET`) and in `Podfile` if one exists. Value ≥ the installed Flutter's minimum supported iOS. Record it. |
| Permissions | Android: only `INTERNET` (normal permission). iOS: no usage-description keys. |
| Cleartext | Debug manifest only. No global iOS ATS exception. |

**Pending (later stages; mark "pending", not CHANGES)**:
- microphone permission and rationale (stage 5)
- privacy policy, Data Safety form, App Privacy details, PrivacyInfo.xcprivacy (before release)
- in-app account deletion (stage 2+)
- sign-in policy (stage 2)
- content rating and UGC/AI-content policy (stages 4/7)
- store listing metadata and screenshots (stage 9)
- billing: N/A unless added

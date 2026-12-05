# Job request: Voxa stage 2 — Authentication

Factory: /flutter-factory
Full project spec: docs/voxa-spec.md. This job covers ONLY build-order step 2.
Previous job: factory/001-voxa-scaffold (read retro.md and decision.md).

## Orchestrator notes
- Test commands: see CLAUDE.md "Tech Stack and Commands". Host JDK is 17, so run `./mvnw` inside the JDK 21 image as documented there. Testcontainers inside that container needs the Docker socket: mount `-v //var/run/docker.sock:/var/run/docker.sock` (and set `TESTCONTAINERS_HOST_OVERRIDE=host.docker.internal` if needed), or run the integration test in GitHub CI and record the CI result. Report exactly where each test ran.
- GitHub remote exists (origin, https://github.com/Omarahmed1925/voxa). Push the feature branch to get CI results: `git push -u origin factory/002-voxa-auth`. Never push to main.
- Flutter is 3.50.2 / Dart 3.14.2. Import Material via `package:material_ui/material_ui.dart` (see knowledge/flutter-conventions.md).
- A first-time Gradle 9.5 distribution download may still be running in the background on this host. If `flutter build apk` blocks on it, do not kill java/Gradle processes; record that the APK build/emulator check is pending and continue. Emulator checks run once Gradle is available.
- Flutter conventions: .claude/skills/flutter/SKILL.md (Riverpod replaces Cubit per §12; keep the data/domain/presentation layout from stage 1).

## Scope

### Backend
- Flyway V2: users and refresh_tokens tables exactly as in the spec, with a unique index on users.email (case-insensitive) and an index on refresh_tokens(user_id)
- Replace the stage-1 permit-all chain with a stateless JWT SecurityFilterChain: /api/v1/auth/**, /api/v1/health, and Swagger are public; everything else needs auth
- POST /auth/register, /auth/login, /auth/refresh, /auth/logout as in the spec
- Access token valid for 15 min, refresh token for 30 days. Refresh tokens are stored hashed and rotated on every refresh. Reusing a revoked refresh token revokes all of that user's tokens.
- BCrypt passwords; validation (email format, password at least 8 chars with a letter and a digit, display name 2–50 chars)
- Errors use the spec's {code, message, timestamp} shape with codes: VALIDATION_ERROR, EMAIL_TAKEN, INVALID_CREDENTIALS, TOKEN_EXPIRED, TOKEN_INVALID, UNAUTHORIZED
- Login errors never reveal whether the email exists
- JWT secret from an env var, and the app refuses to start in prod if it's missing or shorter than 32 bytes
- GET /api/v1/me → current user (used by the app to check the session)
- Swagger shows the bearer auth scheme

### Mobile
- Login and Register screens: validation that mirrors the backend rules, loading states, inline field errors, mapping each error code to a friendly message
- Tokens in flutter_secure_storage
- dio interceptor: attach the access token; on 401 TOKEN_EXPIRED, refresh once (only one refresh at a time even when several requests fail together), retry, and on refresh failure clear tokens and go to Login
- Splash: if there's a stored token, call /me and go to Home or Login. Keep the health check for the "backend unreachable" state.
- Home: a placeholder screen with "Hi, <displayName>" and a Logout button (real Home comes in stage 3)
- go_router redirect guard based on auth state

### Docs
- Update docs/openapi.yaml and the README stage table and env vars

## Carry-forward from job 001 (factory/001-voxa-scaffold/decision.md, items 1–4 — each must be ticked in build.md)
1. Debug body logging captures credentials: `mobile/lib/data/api/dio_factory.dart` logs request/response bodies in debug. Turn off body logging, or redact auth paths and fields (password, accessToken, refreshToken, Authorization).
2. Validate `JWT_SECRET` at startup via a `@Validated @ConfigurationProperties` class (`@NotBlank`), rejecting the `.env.example` placeholder and anything shorter than 32 bytes (256 bits, HS256); also give clear fail-fast messages for DB variables outside compose.
3. `SplashViewModel.retry()` only catches `AppException`, so other errors leave it at `AsyncLoading` forever. Use `AsyncValue.guard` or a final catch setting `AsyncError`, with a test for retry + non-AppException error.
4. Add a Testcontainers (or CI `services: postgres:16-alpine`) migration test running Flyway + JPA `ddl-auto: validate` against real Postgres 16, now that users/refresh_tokens exist.
Also apply the decision's schema guidance (item 5: timestamptz with UTC JDBC time zone, constraints + indexes, forward-only migrations, same Postgres image variant everywhere) and item 6 (trim ConstraintViolation property path to the leaf field name).

## Acceptance criteria
1. Register → login → /me → refresh → logout all work through Swagger and the app
2. Expired access token is refreshed silently. A reused refresh token is rejected and kills the session.
3. Tests: service unit tests for token rotation and reuse detection; @WebMvcTest for each auth endpoint, including error codes; one Testcontainers integration test for the full register → refresh → logout flow; Flutter unit tests for the interceptor (single-flight refresh) and widget tests for the login form validation and error display
4. All four retro carry-forward items done, and each one ticked in build.md
5. ./mvnw test, flutter analyze, and flutter test pass locally and in GitHub CI
6. Store compliance: auth exists from this stage on, so record "in-app account deletion required before release (App Store + Play)" as a pending item scheduled for a later stage, not CHANGES. Check that no passwords or tokens are logged anywhere.

# Build 002-voxa-auth - Round 1

Branch `factory/002-voxa-auth` (pushed to `origin`, never to `main`). Scope is build-order stage 2 only.

## Implementation Summary

### Commits (oldest first)
| Commit | Content |
|---|---|
| `05cad36` | V2 migration, jjwt + Testcontainers dependencies, `hibernate.jdbc.time_zone: UTC`, JWT TTL config |
| `c9e84e8` | `DatabaseProperties` fail-fast validation (AC4.2 DB part) + tests |
| `068b305` | Backend auth: register / login / refresh rotation / logout / `/me`, JWT filter, security chain, error codes, JWT secret validation + tests |
| `2f8d1d3` | Testcontainers `SchemaMigrationIntegrationTest` + `AuthFlowIntegrationTest` |
| `d825725` | CI: backend job on `ubuntu-latest` + `actions/setup-java@v6` + `./mvnw -B verify` |
| `7f2cbe4` | Mobile data layer: secure token storage, DTOs, mappers, repo, use cases, single-flight `AuthInterceptor`, error codes, validators + tests |
| `230f77c` | Mobile presentation: Login / Register / Home, auth state, router guard, splash changes + widget tests |
| `c047154` | README Auth section, `.env.example` JWT docs, compose TTL passthrough, `docs/openapi.yaml` re-export |
| `95ab418` | Emulator screenshots in `factory/002-voxa-auth/evidence/` |
| (this) | `build.md` |

Note: `7f2cbe4` contains `core/router/app_router.dart`, which already references the screens added in `230f77c`, so `7f2cbe4` on its own does not compile the app. The two mobile commits belong together; every pushed head (`230f77c` and later) is green.

### Files Changed (vs `main`, excluding `factory/`)
Backend main (`backend/src/main/java/com/omar/voxa/`):
- `auth/`: `AuthController`, `AuthService`, `RefreshToken`, `RefreshTokenRepository`, `RefreshTokenService`, `RotatedRefreshToken`
- `auth/dto/`: `AuthResponse`, `LoginRequest`, `LogoutRequest`, `RefreshRequest`, `RegisterRequest`. Each `toString` redacts secrets.
- `auth/validation/`: `AuthRules`, `ValidPassword`(+`Validator`), `CodePointLength`(+`Validator`)
- `user/`: `User`, `UserRepository`, `UserResponse`, `UserService`, `MeController`
- `security/`: `JwtProperties`, `ValidJwtProperties`, `JwtPropertiesValidator`, `JwtSecretPolicy`, `JwtService`, `AccessTokenResult`, `AuthenticatedUser`, `JwtAuthenticationFilter`, `SecurityErrorWriter`, `RestAuthenticationEntryPoint`, `RestAccessDeniedHandler`, `PasswordConfig`
- `common/error/`: `ErrorCode`, `ApiException`, `EmailTakenException`, `InvalidCredentialsException`, `TokenExpiredException`, `TokenInvalidException`, `TokenKind`, `AuthChallenge`, plus modified `GlobalExceptionHandler`
- `config/`: `DatabaseProperties`, `ValidDatabaseProperties`, `DatabasePropertiesValidator`, `DatabaseConfig` (all new). `SecurityConfig` rewritten. `OpenApiConfig` gains `bearerAuth`.
- Other: `VoxaApplication` (configuration-properties scan)
- `backend/src/main/resources/application.yml` (UTC JDBC zone, `voxa.jwt.*`) and `db/migration/V2__users_and_refresh_tokens.sql` (exactly as spec §4)
- `backend/pom.xml`

Backend tests (`backend/src/test/java/com/omar/voxa/`):
- New: `security/JwtServiceTest`, `auth/RefreshTokenServiceTest`, `auth/AuthServiceTest`, `auth/AuthValidationTest`, `auth/AuthControllerTest`, `user/MeControllerTest`, `config/JwtPropertiesValidationTest`, `config/DatabasePropertiesValidationTest`, `PostgresIntegrationTestBase`, `SchemaMigrationIntegrationTest`, `AuthFlowIntegrationTest`, `support/TestSecrets`, `support/SecurityTestConfig`
- Edited: `common/error/GlobalExceptionHandlerTest`, `health/HealthControllerTest`

Mobile (`mobile/lib/`):
- `core/`:
  - `auth/session_events`
  - `error/api_error_codes`, plus `app_exception` (now carries `ServerException.code`)
  - `storage/token_storage`, `storage/secure_token_storage`
  - `validation/auth_rules`, `validation/auth_validators`
  - `theme/app_spacing`
  - Edited: `di/providers`, `router/app_router`, `router/app_routes`
- `data/`:
  - `api/api_call`, `api/auth_interceptor`
  - Edited: `api/api_endpoints`, `api/dio_factory`, `api/error_interceptor`, `api/web_services`
  - `data_sources/auth_remote_data_source(_impl)`, plus edited `health_remote_data_source_impl`
  - `dto/` (auth_response, login_request, refresh_token_request, register_request, user)
  - `mappers/` (auth_request, auth_session, user)
  - `repositories/auth_repo_impl`
- `domain/`:
  - `models/` (auth_session, login_request, register_request, user)
  - `repositories/auth_repo`
  - `use_cases/` (get_current_user, has_stored_session, login, logout, register)
- `presentation/`:
  - `providers/` (auth_state_notifier, login_view_model, register_view_model), plus edited `splash_view_model`
  - `screens/` (login, register, home), plus edited `splash_screen`
  - `widgets/` (auth_form_layout, form_error_banner, password_field, submit_button)
- `mobile/pubspec.yaml` and `pubspec.lock`: added `flutter_secure_storage: ^11.2.0`

Mobile tests (`mobile/test/`):
- `data/api/`: `auth_interceptor_test`, `dio_logging_test`, `error_interceptor_test`
- `data/data_sources/auth_remote_data_source_impl_test`
- `data/repositories/auth_repo_impl_test`
- `core/`: `storage/secure_token_storage_test`, `validation/auth_validators_test`, `router/app_router_test`
- `presentation/`: `login_screen_test`, `register_screen_test`, `home_screen_test`, plus edited `splash_screen_test`
- `helpers/`: `app_harness`, `fakes`

Other:
- `.github/workflows/ci.yml`
- `docs/openapi.yaml`
- `README.md`
- `.env.example`: comments only; the placeholder value is kept
- `docker-compose.yml`: `JWT_ACCESS_TOKEN_TTL` / `JWT_REFRESH_TOKEN_TTL` passthrough with `PT15M` / `P30D` defaults. The spec suggested an empty default, but an empty string fails `Duration` binding.

### Dependency versions (and where confirmed)
| Dependency | Version | Confirmed at |
|---|---|---|
| Spring Boot parent | 3.5.16 | existing `pom.xml` (unchanged) |
| jjwt-api / jjwt-impl / jjwt-jackson | 0.13.0 (`jjwt.version`) | Maven Central `io/jsonwebtoken/jjwt-api/maven-metadata.xml` (latest release) |
| Testcontainers (`junit-jupiter`, `postgresql`) | 1.21.4 | Boot-managed (`spring-boot-dependencies-3.5.16.pom`). No override: 2.0.5 is the newest release, but the Boot BOM pins 1.21.4. The run logs `Testcontainers version: 1.21.4`. |
| spring-boot-testcontainers | 3.5.16 | Boot-managed |
| Flyway / Hibernate / PostgreSQL JDBC | 11.7.2 / 6.6.53 / 42.7.11 | Boot-managed, seen in the startup log |
| actions/setup-java | v6 (v6.3.0 latest) | GitHub releases API |
| flutter_secure_storage | ^11.2.0 → 11.2.0 | pub.dev API. Requires Dart >= 3.8, Flutter >= 3.19, Android minSdk 24 (the plugin manifest declares no permissions). The README recommends default `AndroidOptions()`, which is what we use. |
| flutter_riverpod / go_router / dio | 3.5.0 / 18.1.5 / 5.11.1 | `pubspec.lock` (unchanged constraints from stage 1) |
| Transitive via flutter_secure_storage | `jni` 1.2.1, `jni_flutter` 1.1.0, `path_provider_android` 2.3.1 | `pubspec.lock` |

### Implementation Notes
- **Access token.** HS256 JWT with claims `sub`, `iat`, `exp` and `type=access`. TTL is `PT15M`, configurable.
  - The filter ignores bad tokens on public endpoints.
  - On protected endpoints, a bad token gives 401 with `WWW-Authenticate`: `realm="voxa"`, plus `error="invalid_token"` when a token was presented.
- **Refresh token.** 32 random bytes, encoded as 43-char base64url. Only the SHA-256 hex is stored.
  - Rotation is an atomic conditional `UPDATE ... WHERE revoked = false`. 0 rows updated is treated as reuse.
  - On reuse, every active token of the user is revoked. `@Transactional(noRollbackFor = TokenInvalidException.class)` makes that revocation commit even though the request fails (`RefreshTokenService.java:68`, `:92-94`).
  - The reuse WARN logs only the user id.
- **Login timing.** An unknown email still runs BCrypt(12) against a dummy hash (`AuthService.java:39,56,85`). Passwords over 72 UTF-8 bytes never reach BCrypt.
- **Mobile Dio order.** The main Dio is auth → error → logger. The refresh Dio has no `AuthInterceptor`.
  - Refresh is single-flight via a shared future (`auth_interceptor.dart:103-109`). The replay is marked `extra[retried]`.
  - A rejected refresh (401/400) clears tokens and emits one session-ended event. A network failure during refresh keeps the tokens.
- **Startup validation.** Both `JwtProperties` and `DatabaseProperties` are validated at class level, so the bind-failure report never echoes the rejected value. `DatabaseConfig` makes the `DataSource` depend on `DatabaseProperties`, so the env-var message comes before any connection attempt.
- **CI.** I chose option 1 from spec §7.3: backend on `ubuntu-latest` + `actions/setup-java@v6` (temurin 21, maven cache) running `./mvnw -B verify`. The Dockerfile build stage is unchanged.
- **Login lockout and rate limiting** are deferred to stage 8, as in the spec.
- **Orchestrator APK failure** (`:app:compileDebugJavaWithJavac`: `GeneratedPluginRegistrant.java` could not find `com.it_nomads.fluttersecurestorage`, `com.github.dart_lang.jni`, `com.github.dart_lang.jni_flutter`).
  - Cause: the build ran while the mobile changes were half applied. `flutter_secure_storage` had been added to `pubspec.yaml` and the plugin registrant regenerated, but the plugins had not been resolved yet. `jni` and `jni_flutter` come in transitively (`flutter_secure_storage_windows` → `path_provider` → `path_provider_android` 2.3.1).
  - Fix: `flutter pub get` and then `flutter build apk --debug`, with no `flutter clean` and no code change: `Running Gradle task 'assembleDebug'... 175.8s` / `✓ Built build\app\outputs\flutter-apk\app-debug.apk`. That APK is the one installed on the emulator below.
- **Environment.** Docker Desktop's engine was down mid-task (the `dockerDesktopLinuxEngine` pipe was missing). I restarted Docker Desktop. No Java or Gradle processes were killed.

## Tests

### Local backend: `./mvnw -B test` in `maven:3.9-eclipse-temurin-21` with the Docker socket mounted (spec §7.3 command)
```
MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W)/backend:/app" -v voxa-m2:/root/.m2 -v //var/run/docker.sock:/var/run/docker.sock -e TESTCONTAINERS_HOST_OVERRIDE=host.docker.internal -w /app maven:3.9-eclipse-temurin-21 ./mvnw -B test
(run at HEAD 95ab418, 2026-12-06)
Testcontainers version: 1.21.4
Container postgres:16-alpine started in PT2.307080925S
DbMigrate : Successfully applied 2 migrations to schema "public", now at version v2 (execution time 00:00.034s)
Tests run: 23, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.auth.AuthControllerTest
Tests run: 10, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.auth.AuthServiceTest
Tests run: 28, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.auth.AuthValidationTest
Tests run: 10, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.auth.RefreshTokenServiceTest
Tests run: 3, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 22.87 s -- in com.omar.voxa.AuthFlowIntegrationTest
Tests run: 5, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.common.error.GlobalExceptionHandlerTest
Tests run: 7, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.config.DatabasePropertiesValidationTest
Tests run: 15, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.config.JwtPropertiesValidationTest
Tests run: 3, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.health.HealthControllerTest
Tests run: 8, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 0.179 s -- in com.omar.voxa.SchemaMigrationIntegrationTest
Tests run: 11, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.security.JwtServiceTest
Tests run: 7, Failures: 0, Errors: 0, Skipped: 0 -- in com.omar.voxa.user.MeControllerTest
[INFO] Tests run: 130, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
[INFO] Total time:  49.935 s
```
Both `*IntegrationTest` classes ran locally against a real `postgres:16-alpine` (Testcontainers 1.21.4). I did not need the AC5a fallback.

### Local mobile (`mobile/`)
```
$ dart format --output=none --set-exit-if-changed lib test
Formatted 77 files (0 changed) in 0.14 seconds.
$ flutter analyze
No issues found! (ran in 9.7s)
$ flutter test
00:06 +113: All tests passed!
```

### GitHub CI
| Run | Head | Conclusion | Notes |
|---|---|---|---|
| [47579077141](https://github.com/Omarahmed1925/voxa/actions/runs/47579077141) | `d825725` | success | first run with the runner-based backend job |
| [47663101476](https://github.com/Omarahmed1925/voxa/actions/runs/47663101476) | `230f77c` | success | |
| [47665194499](https://github.com/Omarahmed1925/voxa/actions/runs/47665194499) | `95ab418` (last code/docs commit) | **success**: Backend (mvnw verify) success, Mobile (format, analyze, test) success | |

The run for the `build.md` commit itself is reported in the hand-off; this file cannot contain its own run id.

Lines from the run 47665194499 log:
```
[INFO] Tests run: 3, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 13.51 s -- in com.omar.voxa.AuthFlowIntegrationTest
[INFO] Tests run: 8, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 0.153 s -- in com.omar.voxa.SchemaMigrationIntegrationTest
[INFO] Tests run: 130, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
Successfully applied 2 migrations to schema "public", ...
Formatted 77 files (0 changed) in 0.12 seconds.
No issues found! (ran in 9.0s)
🎉 113 tests passed.
```

### Tests Added
Backend: 130 tests across 12 classes. Counts are from the run logs.
| Class | # | Covers |
|---|---|---|
| `JwtServiceTest` | 11 | claims, 900 s TTL, expired at exp+1 s, tampered / other secret / `alg:none` / `type:refresh` / garbage / empty → Invalid |
| `RefreshTokenServiceTest` | 10 | 64-hex hash ≠ raw token, 43-char token, +30 d; rotate; unknown / expired; revoked → `revokeAllForUser` + Invalid; conditional update 0 → reuse; logout paths |
| `AuthServiceTest` | 10 | normalization, encoding, duplicate + race → `EmailTaken`; unknown email calls `matches(…, dummyHash)`; > 72 bytes never reaches the encoder |
| `AuthValidationTest` | 28 | the §3.4 table; messages never echo the input |
| `AuthControllerTest` | 23 | every endpoint's success and error codes, leaf field names, `WWW-Authenticate`, logout with no header or a garbage header, password never echoed |
| `MeControllerTest` | 7 | 200; `UNAUTHORIZED`; `TOKEN_EXPIRED` (minted 16 min earlier); `TOKEN_INVALID` (bad signature, `Basic`, refresh string, missing user) |
| `JwtPropertiesValidationTest` | 15 | blank / `${JWT_SECRET}` / 31 bytes fail in every profile; 32 bytes pass; placeholder refused in prod and in non-dev profiles; dev WARN without the value |
| `DatabasePropertiesValidationTest` | 7 | each missing or unresolved DB var gives the env-var-naming message |
| `GlobalExceptionHandlerTest` | 5 | anonymous unknown path → 401; authenticated → 404; 405; 500; leaf-name `ConstraintViolation` |
| `HealthControllerTest` | 3 | public with no token, or with a garbage token |
| `SchemaMigrationIntegrationTest` | 8 | V1+V2 success, PG16, indexes, uuid/timestamptz, case-insensitive unique email, code-point name check, cascade delete, 64-char hash check |
| `AuthFlowIntegrationTest` | 3 | the full flow including reuse revocation committed in the DB, hashes ≠ raw, `/v3/api-docs` public with `bearerAuth`, health public / unknown path 401 |

Mobile: 113 tests in total. The new files are listed under Files Changed. They cover:
- 13 interceptor cases, including 3 concurrent 401s → exactly 1 refresh, and 3 waiters → 1 session event
- the AC4.1 log-capture test
- login / register / splash / home widget tests
- the router redirect table

## End-to-end evidence (local `docker compose`, 2026-12-06)

### 1. Stack up, Flyway V2, schema
`docker compose up -d --build` with the existing `.env` (copied from `.env.example`; not printed). The existing `voxa_pgdata` volume was at V1.
```
DbMigrate : Migrating schema "public" to version "2 - users and refresh tokens"
DbMigrate : Successfully applied 1 migration to schema "public", now at version v2 (execution time 00:00.063s)
JwtSecretPolicy : JWT_SECRET is the .env.example placeholder - local development only.
VoxaApplication : Started VoxaApplication in 5.866 seconds (process running for 6.405)

 version |       description        | success
 1       | baseline                 | t
 2       | users and refresh tokens | t
```
```
                           Table "public.users"
    Column     |           Type           | Collation | Nullable | Default
 id            | uuid                     |           | not null |
 email         | character varying(254)   |           | not null |
 password_hash | character varying(100)   |           | not null |
 display_name  | character varying(50)    |           | not null |
 created_at    | timestamp with time zone |           | not null | now()
Indexes:
    "users_pkey" PRIMARY KEY, btree (id)
    "ux_users_email_lower" UNIQUE, btree (lower(email::text))
Check constraints:
    "ck_users_display_name_length" CHECK (char_length(display_name::text) >= 2 AND char_length(display_name::text) <= 50)
Referenced by:
    TABLE "refresh_tokens" CONSTRAINT "refresh_tokens_user_id_fkey" FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE

                                Table "public.refresh_tokens"
   Column   |           Type           | Collation | Nullable |           Default
 id         | bigint                   |           | not null | generated always as identity
 user_id    | uuid                     |           | not null |
 token_hash | character varying(64)    |           | not null |
 expires_at | timestamp with time zone |           | not null |
 revoked    | boolean                  |           | not null | false
Indexes:
    "refresh_tokens_pkey" PRIMARY KEY, btree (id)
    "ix_refresh_tokens_user_id" btree (user_id)
    "uq_refresh_tokens_token_hash" UNIQUE CONSTRAINT, btree (token_hash)
Check constraints:
    "ck_refresh_tokens_token_hash_length" CHECK (char_length(token_hash::text) = 64)
Foreign-key constraints:
    "refresh_tokens_user_id_fkey" FOREIGN KEY (user_id) REFERENCES users(id) ON DELETE CASCADE
```

### 2. curl flow
Output from a curl script; tokens are redacted to their first 8 chars. The login timings include HTTP overhead. All three are about 0.5 s, consistent with BCrypt(12) running on both the wrong-password and the unknown-email paths.
```
$ POST /auth/register (email ' e2e-1796569205@Example.com ', name ' E2E User ')
HTTP 201
{"accessToken": "eyJhbGci...", "refreshToken": "o2VyPY3u...", "user": {"id": "da50f2d5-1220-4766-822e-a3d371ce3513", "email": "e2e-1796569205@example.com", "displayName": "E2E User", "createdAt": "2026-12-06T15:00:05.892419Z"}}

$ POST /auth/register same email in upper case
HTTP 409
{"code": "EMAIL_TAKEN", "message": "An account with this email already exists.", "timestamp": "2026-12-06T15:00:06.775426433Z"}

$ POST /auth/login (536 ms)
HTTP 200
{"accessToken": "eyJhbGci...", "refreshToken": "zrbkGPLG...", "user": {"id": "da50f2d5-1220-4766-822e-a3d371ce3513", "email": "e2e-1796569205@example.com", "displayName": "E2E User", "createdAt": "2026-12-06T15:00:05.892419Z"}}

$ POST /auth/login wrong password (534 ms)
HTTP 401 | WWW-Authenticate: Bearer realm="voxa"
{"code": "INVALID_CREDENTIALS", "message": "Email or password is incorrect.", "timestamp": "2026-12-06T15:00:08.479709057Z"}

$ POST /auth/login unknown email (590 ms)
HTTP 401 | WWW-Authenticate: Bearer realm="voxa"
{"code": "INVALID_CREDENTIALS", "message": "Email or password is incorrect.", "timestamp": "2026-12-06T15:00:09.247560838Z"}

$ GET /me (Bearer A1)
HTTP 200
{"id": "da50f2d5-1220-4766-822e-a3d371ce3513", "email": "e2e-1796569205@example.com", "displayName": "E2E User", "createdAt": "2026-12-06T15:00:05.892419Z"}

$ POST /auth/refresh R1
HTTP 200
{"accessToken": "eyJhbGci...", "refreshToken": "KKBXsqNt...", "user": {"id": "da50f2d5-1220-4766-822e-a3d371ce3513", "email": "e2e-1796569205@example.com", "displayName": "E2E User", "createdAt": "2026-12-06T15:00:05.892419Z"}}

R1=zrbkGPLG... R2=KKBXsqNt...

$ GET /me (Bearer A2)
HTTP 200
{"id": "da50f2d5-1220-4766-822e-a3d371ce3513", "email": "e2e-1796569205@example.com", "displayName": "E2E User", "createdAt": "2026-12-06T15:00:05.892419Z"}

$ POST /auth/refresh R1 again (reuse)
HTTP 401 | WWW-Authenticate: Bearer realm="voxa", error="invalid_token", error_description="The refresh token is invalid"
{"code": "TOKEN_INVALID", "message": "The token is invalid.", "timestamp": "2026-12-06T15:00:11.287816937Z"}

$ POST /auth/refresh R2 (newest, after reuse)
HTTP 401 | WWW-Authenticate: Bearer realm="voxa", error="invalid_token", error_description="The refresh token is invalid"
{"code": "TOKEN_INVALID", "message": "The token is invalid.", "timestamp": "2026-12-06T15:00:11.689439640Z"}

USER_ID=da50f2d5-1220-4766-822e-a3d371ce3513
               user_id                | revoked |          expires_at
--------------------------------------+---------+-------------------------------
 da50f2d5-1220-4766-822e-a3d371ce3513 | t       | 2027-01-05 15:00:05.924459+00
 da50f2d5-1220-4766-822e-a3d371ce3513 | t       | 2027-01-05 15:00:07.443697+00
 da50f2d5-1220-4766-822e-a3d371ce3513 | t       | 2027-01-05 15:00:10.13858+00
(3 rows)

$ POST /auth/login again
HTTP 200
{"accessToken": "eyJhbGci...", "refreshToken": "M-7HJvaB...", "user": {...same user...}}

$ POST /auth/logout R3
HTTP 204

$ POST /auth/logout R3 again (idempotent)
HTTP 204

$ POST /auth/refresh R3 after logout
HTTP 401 | WWW-Authenticate: Bearer realm="voxa", error="invalid_token", error_description="The refresh token is invalid"
{"code": "TOKEN_INVALID", "message": "The token is invalid.", "timestamp": "2026-12-06T15:00:14.129601892Z"}
```
The backend logged the reuse WARN with only the user id:
```
WARN ... RefreshTokenService : Refresh token reuse detected for user da50f2d5-1220-4766-822e-a3d371ce3513; revoked 2 active token(s)
```
There are three WARNs in total: R1 replay (revoked 2), R2 (revoked 0), and R3 after logout (revoked 0). A refresh with a revoked token always counts as reuse (AC1h). Logout itself never triggers it.

### 3. `/me` errors and security-chain edges
```
$ GET /me (no header)
HTTP 401 | WWW-Authenticate: Bearer realm="voxa"
{"code": "UNAUTHORIZED", "message": "Authentication is required.", ...}

$ GET /me (Bearer garbage)
HTTP 401 | WWW-Authenticate: Bearer realm="voxa", error="invalid_token", error_description="The access token is invalid"
{"code": "TOKEN_INVALID", "message": "The token is invalid.", ...}

$ GET /me (Bearer <a refresh token>)
HTTP 401 | WWW-Authenticate: Bearer realm="voxa", error="invalid_token", error_description="The access token is invalid"
{"code": "TOKEN_INVALID", "message": "The token is invalid.", ...}

GET /api/v1/does-not-exist anonymous -> 401
GET /api/v1/does-not-exist with A2 -> 404
GET /api/v1/health with garbage bearer -> 200
GET /swagger-ui.html -> 302
GET /v3/api-docs -> 200
```
Expired access token, with the backend restarted using `JWT_ACCESS_TOKEN_TTL=PT5S` (`printenv` in the container confirmed `PT5S`):
```
$ GET /me immediately
HTTP 200
$ GET /me after 7 s (TTL 5 s)
HTTP/1.1 401
WWW-Authenticate: Bearer realm="voxa", error="invalid_token", error_description="The access token expired"
{"code":"TOKEN_EXPIRED","message":"The token has expired.","timestamp":"2026-12-06T15:01:05.800535274Z"}
$ POST /auth/refresh then GET /me with the new access token
HTTP 200
```

### 4. Swagger / OpenAPI
- I re-exported `docs/openapi.yaml` from `curl -s localhost:8080/v3/api-docs.yaml` on the running stack, keeping the 2-line header. The file is byte-identical to the live doc plus the header.
- It contains:
  - the 5 new operations (`register`, `login`, `refresh`, `logout`, `me`)
  - `securitySchemes.bearerAuth` (`type: http`, `scheme: bearer`, `bearerFormat: JWT`)
  - `security: [bearerAuth]` on `/api/v1/me` only
  - every `ErrorResponse` status
- `/swagger-ui.html` → 302 to the UI, and `/v3/api-docs` → 200, both anonymous.
- **Not done:** clicking "Authorize" in a browser. No browser was driven in this session. The same bearer flow is shown with curl above.

### 5. Startup refusals
Prod profile with the `.env.example` placeholder (`docker compose run --rm --no-deps -e SPRING_PROFILES_ACTIVE=prod -e JWT_SECRET=change-me-to-a-long-random-string backend`), exit 1:
```
Caused by: java.lang.IllegalStateException: JWT_SECRET is the .env.example placeholder; the prod profile refuses it.
```
A 20-byte secret in dev (`-e JWT_SECRET=<20 bytes>`), exit 1. The secret value appears 0 times in the log.
```
APPLICATION FAILED TO START
Description:
Binding to target com.omar.voxa.security.JwtProperties failed:
    Reason: JWT_SECRET (voxa.jwt.secret) must be at least 32 bytes (256 bits) for HS256. Generate one with: openssl rand -base64 48
```
Missing `DB_PASSWORD`, run manually with `java -jar`: `docker run --rm -e JWT_SECRET=<test-only 38 bytes> voxa-backend:latest`. The image ENTRYPOINT is `["java","-jar","/app/app.jar"]`, the dev profile is used, and no DB variables are set. Exit 1:
```
Starting VoxaApplication v0.1.0 using Java 21.0.13.1 with PID 1 (/app/app.jar ...)
The following 1 profile is active: "dev"
APPLICATION FAILED TO START
Description:
Binding to target com.omar.voxa.config.DatabaseProperties failed:
    Reason: DB_PASSWORD is not set (spring.datasource.password). Outside docker compose, export it (see .env.example).
```
- The failure happens while the `flyway` bean is being created: `entityManagerFactory` → `flyway` → `DatabaseProperties` binding.
- The log has no `HikariPool-1 - Starting`, no `PSQLException`, and no connection attempt.

### 6. Log hygiene (each count must be 0)
| Source | Searched for | Count |
|---|---|---|
| Backend container logs (whole compose session) | every raw access/refresh token and password from steps 2-3 and the emulator flow (14 values from a scratch file) | 0 |
| Same | `Emupass123`, `Wrongpass1` (emulator passwords) | 0 |
| Same | `eyJ` | 0 |
| Same | `Bearer ` | 0 |
| Same | the running container's `JWT_SECRET` value (read via `printenv` into a temp file used as the grep pattern, never printed) | 0 |
| Same | the test email | 0 |
| Local Maven test output (both local runs) | `s3cretpass`, `flow-test-pass-9`, `abcdefg1`, `test-only-db-password`, the test JWT secret, `eyJ`, `Bearer `, the `.env.example` placeholder | 0 each |
| CI run 47665194499 log | `s3cretpass`, `flow-test-pass-9`, `Sup3r-Secret-Pass`, `eyJ`, `Bearer `, the test JWT secret | 0 each |
| `flutter test --reporter expanded` output | `s3cretpass`, `Sup3r-Secret-Pass`, `wrong-pass1`, `eyJ`, `Bearer ` | 0 each |
| `mobile/lib` | `print(` / `debugPrint(` | 0 (`grep -rnE "print\(\|debugPrint\(" mobile/lib`) |
| `mobile/` | `shared_preferences` | 0 |

Device logcat check: the app's debug `LogInterceptor` printed only the request line and options (`uri`, `method`, timeouts, `extra`), with no headers or bodies.
- In the app process, the only line matching `password|eyJ|Bearer |refreshToken|accessToken` was `Error: ServerException(statusCode: 401, code: INVALID_CREDENTIALS, message: Email or password is incorrect.)`. The match is the user-facing message text, not a credential.
- Outside the app, `adbd` logged my own `input text` commands. Those are test-harness artifacts.

### 7. Emulator: AVD `Pixel_10_Pro_Fold`, debug APK from the rebuild above, backend at `10.0.2.2:8080`, `JWT_ACCESS_TOKEN_TTL=PT30S`
Driven with `adb shell input` and `uiautomator dump`. Screenshots are in `factory/002-voxa-auth/evidence/`.

**AC1s flow: register → Home → kill and relaunch → Home → Log out → Login → log in → Home**
| Step | Result | Screenshot |
|---|---|---|
| First launch after `pm clear` | Login screen | `01-login-first-launch.png` |
| Register: empty submit | inline `Enter your name` / `Enter your email` / `Enter your password` | `02-register-validation.png` |
| Register Emu / emu-1796569413@example.com | Home `Hi, Emu` | `03-home-after-register.png` |
| `am force-stop` + relaunch | Home `Hi, Emu`, no login | `04-relaunch-lands-on-home.png` |
| (AC2h steps, below) | | |
| Wrong password | banner `Email or password is incorrect.` | `07-login-invalid-credentials.png` |
| Correct password | Home `Hi, Emu` | `08-home-after-login.png` |
| Tap `Log out` | Login screen; the DB row for that token is `revoked = t`; a relaunch stays on Login | `09-login-after-logout.png` |

**AC2h flow**

Silent refresh. After registering and relaunching, the user has one active row:
```
 id | revoked |          expires_at
  7 | f       | 2027-01-05 15:05:22.47199+00
```
I waited 35 s (TTL 30 s), force-stopped and relaunched. The app landed on Home `Hi, Emu` with no Login screen (`05-relaunch-after-access-expiry-silent-refresh.png`):
```
  7 | t       | 2027-01-05 15:05:22.47199+00
  8 | f       | 2027-01-05 15:06:30.192261+00
```
Reuse kills the session. With curl, I logged in as the same user (`Rc=WZoXwbzM...`), refreshed it (`Rn=WcyUfCeI...`), and replayed `Rc`:
```
{"code":"TOKEN_INVALID","message":"The token is invalid.","timestamp":"2026-12-06T15:06:50.093085056Z"}
 id | revoked
  7 | t
  8 | t      <- the app's token, revoked by reuse detection
  9 | t
 10 | t
```
After the app's access token expired (> 30 s), I relaunched. The app's `/me` got `TOKEN_EXPIRED`, the refresh was rejected, and the app landed on Login with the banner `Your session has ended. Please log in again.` (`06-session-ended-after-reuse.png`).

`docker compose down` was run afterwards. The volumes `voxa_pgdata` and `voxa_uploads` are kept, and the emulator was shut down.

## Carry-forward checklist (from job 001)
- [x] **4.1 Debug logging captures no credentials.**
  - Implementation: `mobile/lib/data/api/dio_factory.dart:61-84`. `_addDebugLogger` returns early unless `kDebugMode` (`:62`) and sets `requestHeader/responseHeader/requestBody/responseBody = false` (`:63-66`). It is used by the main Dio (`:42`) and the refresh Dio (`:54`).
  - Test: `mobile/test/data/api/dio_logging_test.dart:14` captures `logPrint` across login, refresh and `/me`. It asserts no password, no tokens, no `Bearer`, and none of `password` / `accessToken` / `refreshToken`.
  - The device logcat above confirms this.
- [x] **4.2 `JWT_SECRET` and DB settings fail fast.**
  - JWT config: `backend/src/main/java/com/omar/voxa/security/JwtProperties.java:15-18` is `@Validated @ValidJwtProperties record`.
  - JWT rules: `security/JwtPropertiesValidator.java:23-49` handles blank, the unresolved `${JWT_SECRET}`, < 32 UTF-8 bytes, and TTL > 0. Messages never contain the value.
  - Placeholder policy: `security/JwtSecretPolicy.java:17-40`. The placeholder is refused in prod and in any non-dev profile. In dev it gets one WARN without the value.
  - DB config: `config/DatabaseProperties.java:11-14` and `config/DatabasePropertiesValidator.java`.
  - Ordering: `config/DatabaseConfig.java:21-27` makes the `DataSource` depend on `DatabaseProperties`.
  - Tests: `backend/src/test/java/com/omar/voxa/config/JwtPropertiesValidationTest.java:60-157` (15 tests) and `config/DatabasePropertiesValidationTest.java` (7 tests).
  - Manual check: the `java -jar` run without `DB_PASSWORD` is in E2E §5.
- [x] **4.3 Splash retry handles every error.**
  - Implementation: `mobile/lib/presentation/providers/splash_view_model.dart:15` (`build`) and `:23` (`retry`) both use `AsyncValue.guard`. `ref.mounted` is checked at `:24,29,31`.
  - Test: `mobile/test/presentation/splash_screen_test.dart:84-100`. The first attempt fails; on retry the health call throws `StateError('boom')`. The test asserts no spinner, the generic message, and the Retry button.
- [x] **4.4 Real-Postgres migration test.**
  - `backend/src/test/java/com/omar/voxa/SchemaMigrationIntegrationTest.java:23-85` has 8 tests: Flyway V1+V2 success, PG 16, indexes, uuid/timestamptz, case-insensitive unique email, name length, cascade, hash length.
  - Base class: `PostgresIntegrationTestBase.java:23-24` (`@ServiceConnection PostgreSQLContainer<>("postgres:16-alpine")`, without `disabledWithoutDocker`).
  - Ran locally (above) and in CI run 47665194499 (`Tests run: 8 ... SchemaMigrationIntegrationTest`).
- [x] **4.5 Schema guidance.**
  - `timestamptz` at `V2__users_and_refresh_tokens.sql:7,17`, and `hibernate.jdbc.time_zone: UTC` at `backend/src/main/resources/application.yml:14`.
  - Named constraints and indexes are in V2, which is forward-only (V1 untouched).
  - `postgres:16-alpine` everywhere: `docker-compose.yml:8`, `PostgresIntegrationTestBase.java:24`, `README.md:105`.
- [x] **4.6 Leaf property names in `ConstraintViolationException`.**
  - Implementation: `backend/src/main/java/com/omar/voxa/common/error/GlobalExceptionHandler.java:59` and `:92-96` (`leafName`).
  - Test: `backend/src/test/java/com/omar/voxa/common/error/GlobalExceptionHandlerTest.java:111` expects `name: size must be between 0 and 3` and checks that neither `validated.` nor the input value appears.

## Acceptance Criteria Status
| AC | Status | Verified where |
|---|---|---|
| 1a register OK | PASS | unit/slice + IT (local container, GitHub CI); curl (local compose) |
| 1b register errors (400, 409 any case, race) | PASS | `AuthControllerTest`, `AuthServiceTest` (race → `EmailTaken`), IT; curl 409 |
| 1c login OK, multiple sessions | PASS | tests; curl (two logins → two rows) |
| 1d login errors, identical bodies, dummy BCrypt | PASS | `AuthControllerTest`, `AuthServiceTest` (`matches(…, dummyHash)`); curl bodies identical, timings 534 / 590 ms |
| 1e /me OK | PASS | `MeControllerTest`, IT, curl |
| 1f /me errors + `WWW-Authenticate` | PASS | `MeControllerTest`; curl (no header, garbage, refresh string, expired with PT5S) |
| 1g refresh rotation | PASS | `RefreshTokenServiceTest`, IT, curl + DB rows |
| 1h refresh errors | PASS | `RefreshTokenServiceTest`, `AuthControllerTest`, IT, curl |
| 1i logout idempotent, no reuse trigger, no access token needed | PASS | tests + curl (204 twice) |
| 1j logout 400 | PASS | `AuthControllerTest` |
| 1k Swagger / OpenAPI document | PASS | IT (`/v3/api-docs` public + `bearerAuth`); live export in `docs/openapi.yaml`; curl 302/200. The browser "Authorize" click is **UNVERIFIED**: no browser was used. |
| 1l security chain | PASS | `GlobalExceptionHandlerTest`, `HealthControllerTest`; curl (anonymous unknown 401, authenticated unknown 404, health with garbage bearer 200) |
| 1m schema V2 exactly §4, validate | PASS | `SchemaMigrationIntegrationTest` (local container + CI); compose Flyway log + `\d` |
| 1n Register screen | PASS | `register_screen_test` (local + CI); emulator (inline validation, success → Home) |
| 1o Login screen | PASS | `login_screen_test`; emulator (invalid-credentials banner, session-ended banner) |
| 1p Splash | PASS | `splash_screen_test`; emulator (no token → Login, token → Home) |
| 1q Home placeholder + Log out | PASS | `home_screen_test`; emulator (`Hi, Emu`, Log out → Login, DB row revoked) |
| 1r router guard | PASS | `app_router_test` (local + CI) |
| 1s e2e evidence | PASS | curl (local compose) + emulator screenshots 01-09. Swagger UI click not done (see 1k). |
| 2a `TOKEN_EXPIRED` + header | PASS | `MeControllerTest`; curl with PT5S |
| 2b silent refresh + replay | PASS | `auth_interceptor_test`; emulator (screenshot 05 + rows 7→8) |
| 2c single-flight | PASS | `auth_interceptor_test` (3 concurrent → 1 refresh; late stale 401 → replay without refresh). Unit tests only. |
| 2d no loops / no refresh on `/auth/*` | PASS | `auth_interceptor_test` |
| 2e refresh rejected → clear + one event + Login banner | PASS | `auth_interceptor_test`, `app_router_test`; emulator (screenshot 06) |
| 2f refresh network failure keeps tokens | PASS | `auth_interceptor_test`. Unit tests only. |
| 2g reuse detection commits revoke-all, WARN with user id only | PASS | `RefreshTokenServiceTest`, IT (DB rows after the failed request); curl + DB rows + WARN line |
| 2h device evidence | PASS | emulator (PT30S): silent refresh on relaunch, curl replay, app → Login with banner |
| 3a-3f tests | PASS | 130 backend + 113 mobile, local + CI. No real network in tests. Non-IT backend tests need no DB. |
| 4.1-4.6 carry-forward | PASS | see checklist |
| 5a `./mvnw -B test` local in JDK 21 image with socket | PASS | local container (130/130, IT included) |
| 5b format / analyze / test | PASS | local + CI |
| 5c branch pushed, CI green in both jobs, ITs ran | PASS | run 47665194499 for `95ab418`. The run for the final `build.md` commit is reported in the hand-off. |
| 6a account deletion recorded as pending | PASS | this file (below) + `README.md` "Pending before release" |
| 6b no secrets in logs | PASS | greps in E2E §6 (backend container, Maven, CI, flutter test, logcat) |
| 6c no new permissions, cleartext debug-only, tokens only in secure storage | PASS | `git diff main -- mobile/android mobile/ios` is empty. The merged debug manifest has `INTERNET` plus the AndroidX-generated app-private `DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION`. `usesCleartextTraffic` appears only in `src/debug/AndroidManifest.xml`. No `shared_preferences`. |

## Pending / Deferred (not CHANGES)
- **In-app account deletion is required before release (App Store + Play).** Proposed for stage 8 (Profile screen, `DELETE /api/v1/me` cascading via the FK). Play also expects a web deletion-request link; confirm on the Play policy page at implementation time.
- Privacy policy and the Data Safety / App Privacy declarations (email and display name are now collected).
- An App Review demo account.
- Rate limiting, brute-force protection and login lockout (stage 8).
- Cleanup of expired and revoked refresh tokens.
- HTTPS for release builds, and an explicit `SPRING_PROFILES_ACTIVE=prod` (the default `dev` profile accepts the placeholder secret with a WARN).
- iOS build/run: not possible on this Windows host.
- The Swagger UI "Authorize" click-through (spec §7.4 step 4, screenshot optional) was not performed in a browser.
- Unverified seed from spec §9: the Apple guideline 4.8 wording for "Sign in with Apple" was not re-checked. It does not trigger here, because sign-in is email/password only.

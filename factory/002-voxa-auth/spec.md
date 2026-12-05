# Spec 002: Voxa Stage 2 - Authentication

Scope source: `factory/002-voxa-auth/request.md` (authoritative). Background: `docs/voxa-spec.md`, **build-order step 2 only**. Starting point: the stage-1 code on this branch (`factory/001-voxa-scaffold/build.md`, `decision.md`, `retro.md`). Flutter conventions: `.claude/skills/flutter/SKILL.md`, with Riverpod in place of Cubit (§12) and the stage-1 `core/ data/ domain/ presentation/` layout kept. Toolchain: Flutter 3.50.2 / Dart 3.14.2. Import Material from `package:material_ui/material_ui.dart`.

## 1. User Story

As a Voxa user, I want to create an account, log in, and stay logged in across app restarts without re-typing my password. A leaked or replayed refresh token must end my session instead of giving someone else access. This lets later stages (conversations, chat, usage limits) attach data and limits to me.

## 2. Acceptance Criteria

Each top-level AC matches the request.md AC with the same number. Contracts referenced as §3.x are in section 3.

### AC1 - Register → login → /me → refresh → logout work through Swagger and the app

Backend (every case is covered by a test listed in §7):
- **1a register OK**: `POST /api/v1/auth/register` with a valid body returns **201** and an `AuthResponse` (§3.2). The email is stored and returned trimmed and lower-cased. The password is stored only as a BCrypt hash.
- **1b register errors**: an invalid email, password, or display name (rules in §3.4), a missing field, or malformed JSON returns **400 `VALIDATION_ERROR`**. An email that already exists in any letter case returns **409 `EMAIL_TAKEN`**, and so does a concurrent duplicate insert that hits the unique index.
- **1c login OK**: `POST /api/v1/auth/login` returns **200** `AuthResponse`. Each login creates a new refresh token, so several devices can be logged in at once.
- **1d login errors**: an unknown email and a wrong password both return **401 `INVALID_CREDENTIALS`** with byte-identical bodies (apart from `timestamp`). A blank or missing field returns 400 `VALIDATION_ERROR`. The no-user path still runs a BCrypt comparison against a dummy hash, so its timing matches the wrong-password path (§5.4).
- **1e /me OK**: `GET /api/v1/me` with a valid access token returns **200** `UserResponse` (§3.2).
- **1f /me errors**: no `Authorization` header gives **401 `UNAUTHORIZED`**. An expired access token gives **401 `TOKEN_EXPIRED`**. A malformed token, bad signature, `alg:none`, wrong `type` claim, non-Bearer scheme, or unknown user id gives **401 `TOKEN_INVALID`**. Every 401 carries a `WWW-Authenticate` header (§3.3).
- **1g refresh OK (rotation)**: `POST /api/v1/auth/refresh` with a valid refresh token returns **200** `AuthResponse` with a new access token and a **new** refresh token. The presented token is marked `revoked = true` in the same transaction.
- **1h refresh errors**: an unknown token gives **401 `TOKEN_INVALID`**. An expired, unrevoked token gives **401 `TOKEN_EXPIRED`**. A revoked token is treated as reuse (AC2g) and gives **401 `TOKEN_INVALID`**. A blank or missing field gives 400 `VALIDATION_ERROR`.
- **1i logout OK (idempotent)**: `POST /api/v1/auth/logout` returns **204** and revokes only the presented refresh token. Unknown, already-revoked, or expired tokens also return 204 with no other effect. Logout never triggers reuse detection. It needs no access token, so it works after the access token has expired.
- **1j logout errors**: a blank or missing `refreshToken` gives 400 `VALIDATION_ERROR`.
- **1k Swagger**: `/swagger-ui.html`, `/swagger-ui/**`, `/v3/api-docs/**` and `/v3/api-docs.yaml` are reachable without a token. The OpenAPI document defines security scheme `bearerAuth` (`type: http`, `scheme: bearer`, `bearerFormat: JWT`). `/api/v1/me` requires `bearerAuth`. The auth endpoints do not. Every operation documents its success schema and its `ErrorResponse` statuses.
- **1l security chain**: implemented as specified in §5.5. Public endpoints ignore a bad or expired `Authorization` header instead of rejecting it. An unknown path without a token gives 401 `UNAUTHORIZED`, and with a valid token gives 404 `NOT_FOUND`. This **intentionally changes** the stage-1 behaviour for anonymous unknown paths.
- **1m schema**: Flyway `V2__users_and_refresh_tokens.sql` is exactly as in §4. It applies on top of V1, and the app starts with `ddl-auto: validate`.

Mobile:
- **1n Register screen**: has Name, Email and Password fields. Client-side validation mirrors §3.4, with errors shown inline under each field. The submit button `Create account` shows a progress indicator and is disabled while the request runs, which also blocks double submit. `EMAIL_TAKEN` appears inline on the Email field. Other server and network errors appear as a form-level message (§6.6). On success the app lands on Home.
- **1o Login screen**: has Email and Password fields (password with a show/hide toggle) and a `Log in` button with the same loading and disabled behaviour. `INVALID_CREDENTIALS` appears as a form-level message `Email or password is incorrect.`, never on a single field. There is a link to Register and back. If the user arrived because the session ended (AC2e), a one-time banner says `Your session has ended. Please log in again.`
- **1p Splash**: (1) runs the existing health check. If it fails, the stage-1 error + Retry view stays. (2) If no refresh token is stored, go to Login. (3) If one is stored, call `/me`. Success goes to Home. A 401 that survives the interceptor (refresh rejected) goes to Login. A network or server error shows error + Retry and keeps the tokens.
- **1q Home placeholder**: shows exactly `Hi, <displayName>` and a `Log out` button. Log out calls `/auth/logout` (best effort: a network failure does not block it), clears secure storage, and goes to Login.
- **1r router guard**: go_router `redirect` follows the auth state (§6.5). Unauthenticated access to `/home` redirects to `/login`. Authenticated access to `/`, `/login` or `/register` redirects to `/home`. Unknown state stays on `/`.
- **1s end-to-end evidence** (§7.4): the curl transcript and the Swagger "Authorize" flow cover register→login→/me→refresh→logout. The emulator flow is: register → Home → kill and relaunch (lands on Home with no login) → Log out → Login → log in → Home. Screenshots go in `factory/002-voxa-auth/evidence/`. If Gradle or the emulator is unavailable (request.md caveat), mark the item **UNVERIFIED - pending Gradle/emulator**, never PASS.

### AC2 - Silent refresh; refresh-token reuse kills the session
- **2a** An expired access token on a protected endpoint gives 401 with body `code = "TOKEN_EXPIRED"` and `WWW-Authenticate: Bearer error="invalid_token", error_description="The access token expired"`. **The client relies only on the body `code`.** The header is there for standards compliance (RFC 6750).
- **2b** The app's `AuthInterceptor` handles 401 `TOKEN_EXPIRED` on an authenticated request. It calls `/auth/refresh` once through a **separate Dio that has no `AuthInterceptor`**, saves the new token pair, replays the original request with the new access token, and resolves the caller with the replayed response. The user sees nothing.
- **2c single-flight**: when N authenticated requests fail with `TOKEN_EXPIRED` at the same time, exactly **one** refresh call is made. All N requests are retried with the new token. A 401 that arrives after a refresh has already finished, where the token it sent differs from the stored one, is retried with the stored token and does not refresh again.
- **2d no loops**: a replayed request is marked `retried`. If it gets a 401 again, the error passes through with no second refresh. The interceptor never refreshes for `/auth/*` requests.
- **2e refresh rejected**: if `/auth/refresh` answers 401 or 400, the interceptor clears both tokens, emits one session-ended event (even when several requests were waiting), and passes the original error on. The auth state becomes `Unauthenticated(sessionEnded)` and the router goes to Login with the banner from 1o. Any other 401 code on an authenticated request (`TOKEN_INVALID`, `UNAUTHORIZED`) gets the same clear-and-logout treatment with no refresh attempt.
- **2f refresh network failure**: if the refresh call fails with a timeout or connection error, the tokens are **kept**, no logout happens, and the caller gets a `NetworkException`. This is a deliberate reading of request.md: "refresh failure" means the backend rejected the refresh. Being offline must not log the user out.
- **2g reuse detection**: presenting a refresh token that has already been rotated or revoked sets `revoked = true` on **every** refresh token of that user, returns 401 `TOKEN_INVALID`, and logs one WARN containing the user id only (never the token or the email). The revocation **commits even though the request fails** (§5.3). After that, the legitimate holder's newest refresh token is rejected too, so the app's next refresh fails and AC2e logs it out.
- **2h device evidence**: run the backend with `JWT_ACCESS_TOKEN_TTL=PT30S`, log in on the emulator, wait more than 30 s, relaunch. The app lands on Home without the Login screen. Backend evidence: the user's `refresh_tokens` rows show one revoked and one new active row. Then replay the old refresh token with curl. The app's next refresh fails and the app goes to Login with the banner. The same caveat as 1s applies.

### AC3 - Tests (the full list with assertions is in §7)
- **3a** Service unit tests (JUnit 5 + Mockito, fixed `Clock`) for token rotation and reuse detection: `RefreshTokenServiceTest`, `AuthServiceTest`, `JwtServiceTest`.
- **3b** `@WebMvcTest` for each auth endpoint and `/me`, including every error code in AC1: `AuthControllerTest`, `MeControllerTest`.
- **3c** One Testcontainers integration test of the full register → login → /me → refresh → reuse → logout flow against `postgres:16-alpine`: `AuthFlowIntegrationTest`.
- **3d** Flutter unit tests for the interceptor, including single-flight refresh: `test/data/api/auth_interceptor_test.dart`.
- **3e** Flutter widget tests for login form validation and error display: `login_screen_test.dart`, `register_screen_test.dart`.
- **3f** No test calls the real network. Backend tests outside the `*IntegrationTest` classes do not need a database.

### AC4 - Carry-forward from job 001: each item ticked in build.md under "Carry-forward 1-4", with evidence
- **4.1 Debug logging captures no credentials.** In `DioFactory`, `LogInterceptor` runs only when `kDebugMode`, with `requestBody: false, responseBody: false, requestHeader: false, responseHeader: false`. The refresh Dio uses the same settings. A test captures `logPrint` during a login, a refresh and a `/me` call. It asserts that the output contains none of: the password, the access token, the refresh token, `Bearer`, `password`, `accessToken`, `refreshToken`. Bodies are turned off rather than redacted because that is simpler and safe by construction.
- **4.2 `JWT_SECRET` and DB settings fail fast** (§5.6):
  - `JwtProperties` is a `@Validated @ConfigurationProperties("voxa.jwt")` record.
  - Startup fails in **every** profile when the secret is blank, still the unresolved literal `${JWT_SECRET}`, or shorter than 32 UTF-8 bytes.
  - In **prod**, startup also fails when the secret is the `.env.example` placeholder.
  - In **dev**, the placeholder is accepted with one WARN that does not include the value, so the zero-edit `cp .env.example .env` path keeps working. The placeholder is 33 bytes long, so the length check alone does not reject it.
  - Missing DB variables give a message naming the env var instead of a Postgres auth error.
  - Tested with `ApplicationContextRunner`, plus one manual `java -jar` run without `DB_PASSWORD`, pasted into build.md.
- **4.3 Splash retry handles every error.** `SplashViewModel` uses `AsyncValue.guard` in both `build` and `retry`, checking `ref.mounted`. A widget test makes the first attempt fail, then has `retry()` throw a non-`AppException` (`StateError`). The test asserts the error view (generic message + Retry) is shown, not a stuck spinner.
- **4.4 Real-Postgres migration test.** `SchemaMigrationIntegrationTest` runs Flyway V1+V2 and Hibernate `ddl-auto: validate` against Testcontainers `postgres:16-alpine` (the same image as compose). It runs in GitHub CI on every push.
- Guidance items, also ticked:
  - **4.5**: `timestamptz` + `hibernate.jdbc.time_zone: UTC`, constraints and indexes, a forward-only V2, and the same `postgres:16-alpine` image in compose, Testcontainers and README.
  - **4.6**: `ConstraintViolationException` messages use only the leaf property name (`email: ...`, not `register.request.email: ...`), with a test.

### AC5 - Commands pass locally and in GitHub CI
- **5a** `./mvnw -B test` passes in `maven:3.9-eclipse-temurin-21` with the Docker socket mounted (§7.3). If Testcontainers cannot reach Docker from that container on this host, run the unit and slice tests locally with `-Dtest='!*IntegrationTest' -Dsurefire.failIfNoSpecifiedTests=false`, take the integration-test result from CI, and **state exactly where each test ran** in build.md.
- **5b** In `mobile/`: `dart format --output=none --set-exit-if-changed lib test`, `flutter analyze` (`No issues found!`), and `flutter test` all pass.
- **5c** Push `factory/002-voxa-auth` to `origin` (never `main`). The GitHub Actions run for the final commit is green in both jobs. Record the run URL and conclusion in build.md. The backend log must show the `*IntegrationTest` classes ran, not skipped.

### AC6 - Store compliance and no secrets in logs (§9)
- **6a** The pending item **"In-app account deletion required before release (App Store + Play)"** is recorded in build.md and README as scheduled for a later stage. It is pending, **not CHANGES**.
- **6b** No password, access token, refresh token or `JWT_SECRET` appears in any log. Evidence: the greps in §7.4 step 6 over backend logs (compose run + test run) and over the `flutter test` output.
- **6c** No new Android or iOS permissions. Cleartext stays debug-only. Tokens live only in `flutter_secure_storage`, never in shared preferences or plain files.

## 3. API Contracts (all under `/api/v1`, JSON, UTF-8)

### 3.1 Endpoints
| Method/path | Auth | Request body | Success | Errors |
|---|---|---|---|---|
| `POST /auth/register` | public | `RegisterRequest` | **201** `AuthResponse` (no `Location`) | 400 `VALIDATION_ERROR`, 409 `EMAIL_TAKEN` |
| `POST /auth/login` | public | `LoginRequest` | **200** `AuthResponse` | 400 `VALIDATION_ERROR`, 401 `INVALID_CREDENTIALS` |
| `POST /auth/refresh` | public | `RefreshRequest` | **200** `AuthResponse` (rotated pair) | 400 `VALIDATION_ERROR`, 401 `TOKEN_EXPIRED`, 401 `TOKEN_INVALID` |
| `POST /auth/logout` | public | `LogoutRequest` | **204** empty | 400 `VALIDATION_ERROR` |
| `GET /me` | bearer | - | **200** `UserResponse` | 401 `UNAUTHORIZED` / `TOKEN_EXPIRED` / `TOKEN_INVALID` |
| `GET /health` | public | - | 200 (unchanged) | - |

### 3.2 Bodies (Java records in `auth.dto` / `user`)
```jsonc
// RegisterRequest
{ "email": "Omar@Example.com ", "password": "s3cretpass", "displayName": " Omar " }
// LoginRequest
{ "email": "omar@example.com", "password": "s3cretpass" }
// RefreshRequest and LogoutRequest
{ "refreshToken": "9fQ1m2...43-char base64url..." }
// AuthResponse (register 201, login 200, refresh 200)
{
  "accessToken": "eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiI...",
  "refreshToken": "9fQ1m2...",
  "user": { "id": "0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11", "email": "omar@example.com",
            "displayName": "Omar", "createdAt": "2026-12-06T10:00:00Z" }
}
// UserResponse (GET /me) - same object as AuthResponse.user
{ "id": "0b6f...", "email": "omar@example.com", "displayName": "Omar", "createdAt": "2026-12-06T10:00:00Z" }
```
- Request records normalize in their compact constructor before validation runs: `email` is stripped and lower-cased with `Locale.ROOT`, and `displayName` is stripped. `password` is **never** trimmed or changed.
- Responses never contain `password`, `passwordHash`, `tokenHash` or internal ids. Entities never leave the service layer.
- `refreshToken` in requests: `@NotBlank @Size(max = 256)`.

### 3.3 Error codes and statuses (body is always `{code, message, timestamp}`)
| Code | HTTP | Message (written server-side, never copied from exception text) | Why this status |
|---|---|---|---|
| `VALIDATION_ERROR` | 400 | `"<leafField>: <msg>; ..."` sorted, or `"The request is malformed or invalid."` for unreadable JSON | Client sent a bad request; unchanged from stage 1 |
| `EMAIL_TAKEN` | 409 | `An account with this email already exists.` | Conflicts with existing resource state |
| `INVALID_CREDENTIALS` | 401 | `Email or password is incorrect.` | Authentication failed |
| `TOKEN_EXPIRED` | 401 | `The token has expired.` | Credential no longer valid; RFC 6750 `invalid_token` |
| `TOKEN_INVALID` | 401 | `The token is invalid.` | Same |
| `UNAUTHORIZED` | 401 | `Authentication is required.` | No credentials on a protected resource |

- Validation messages never echo rejected values. Custom messages replace defaults that would print a regex.
- Every 401 includes `WWW-Authenticate: Bearer realm="voxa"`. `TOKEN_EXPIRED` and `TOKEN_INVALID` add `error="invalid_token"` and an `error_description` (RFC 6750 §3).
- Add a 403 `FORBIDDEN` JSON `AccessDeniedHandler` now (no roles exist yet) so stage 3 ownership checks already have the right shape.
- Implementation: an `ErrorCode` enum (code, status, default message) and an `ApiException` (`EmailTakenException`, `InvalidCredentialsException`, `TokenExpiredException`, `TokenInvalidException`). `GlobalExceptionHandler` and `RestAuthenticationEntryPoint` both build bodies from the enum and the injected `Clock`, so 401s look the same whether they come from a filter or a controller.

### 3.4 Validation rules (identical on backend and mobile; constants in `AuthRules.java` and `auth_rules.dart`)
| Field | Rule | Backend | Mobile |
|---|---|---|---|
| email | required; ≤ 254 chars; matches `^[^\s@]+@[^\s@]+\.[^\s@]+$` (after strip + lower-case) | `@NotBlank @Size(max=254) @Pattern(regexp=AuthRules.EMAIL_PATTERN)` (not `@Email`, so both sides use the same regex) | same `RegExp` |
| password (register) | 8+ **code points**; ≤ 72 **UTF-8 bytes** (the BCrypt input limit; Spring Security rejects longer input); at least one letter `\p{L}` and one ASCII digit `[0-9]` | custom `@ValidPassword` | `runes.length`, `utf8.encode().length`, `RegExp(r'\p{L}', unicode: true)` |
| password (login) | required only. Over 72 bytes → `INVALID_CREDENTIALS`, without calling the encoder | `@NotBlank` | required |
| displayName | after strip, 2-50 **code points** (matches Postgres `char_length`) | custom `@CodePointLength(min=2,max=50)` + `@NotNull` | `trim().runes.length` |

Shared mirror cases, asserted in **both** `AuthValidationTest` (backend) and `auth_validators_test.dart` (mobile):
- valid: `omar@example.com`, `abcdefg1`, `pässwörd1`, `Al`, a 50-char name, `😀😀`
- invalid: `omar@example`, `omar example.com`, `""`, a 255-char email, `abcdef1` (7), `abcdefgh` (no digit), `12345678` (no letter), `"a1" + "é"×36` (74 bytes), `A`, `"  A  "`, a 51-char name, `😀` (1 code point)

## 4. Schema - `backend/src/main/resources/db/migration/V2__users_and_refresh_tokens.sql`
```sql
-- Stage 2: authentication. Forward-only: never edit after it has been applied; fix forward with V3+.
CREATE TABLE users (
    id            uuid         PRIMARY KEY,                  -- generated by Hibernate (GenerationType.UUID)
    email         varchar(254) NOT NULL,                     -- stored normalized (trimmed, lower-case)
    password_hash varchar(100) NOT NULL,                     -- BCrypt ($2a$/$2b$, 60 chars; headroom for format changes)
    display_name  varchar(50)  NOT NULL,
    created_at    timestamptz  NOT NULL DEFAULT now(),
    CONSTRAINT ck_users_display_name_length CHECK (char_length(display_name) BETWEEN 2 AND 50)
);
-- Case-insensitive uniqueness. Backstop for the app-side normalization and the concurrent-register race.
CREATE UNIQUE INDEX ux_users_email_lower ON users (lower(email));

CREATE TABLE refresh_tokens (
    id         bigint GENERATED ALWAYS AS IDENTITY PRIMARY KEY,
    user_id    uuid        NOT NULL REFERENCES users (id) ON DELETE CASCADE,
    token_hash varchar(64) NOT NULL,                         -- hex SHA-256 of the raw token; raw token never stored
    expires_at timestamptz NOT NULL,
    revoked    boolean     NOT NULL DEFAULT false,
    CONSTRAINT uq_refresh_tokens_token_hash UNIQUE (token_hash),
    CONSTRAINT ck_refresh_tokens_token_hash_length CHECK (char_length(token_hash) = 64)
);
CREATE INDEX ix_refresh_tokens_user_id ON refresh_tokens (user_id);   -- revoke-all + cascade delete
```
Decisions:
- **Columns exactly as in voxa-spec**. No `created_at` or family column on `refresh_tokens`. "Revoke all of the user's tokens" needs only `user_id`.
- **`lower(email)` unique index instead of `citext`**:
  - It needs no extension and no `CREATE EXTENSION` privilege.
  - With `citext`, Hibernate `ddl-auto: validate` would see `citext` where it expects `varchar` and fail.
  - Collation/ctype behaviour is the same everywhere because the same alpine image is used everywhere.
  - Repository lookups use `where lower(u.email) = :email` with the already-normalized value, so the expression index serves them.
- **`users.id` is `uuid`, not BIGINT** (deviates from `database.md` "BIGINT for IDs"). The id is exposed as the JWT `sub` and in API responses, so it must not be enumerable. `refresh_tokens.id` is internal, so it is BIGINT identity.
- `varchar(64)` rather than `char(64)`: Hibernate validate maps `String` to `varchar`, and `bpchar` would fail validation.
- JPA: `Instant` fields, `spring.jpa.properties.hibernate.jdbc.time_zone: UTC`, `@Table(name = "users")` (`user` is reserved).
- Expired and revoked rows are not purged in this stage. This is recorded as a pending item (§8).

## 5. Backend Design

### 5.1 Packages (extend `com.omar.voxa`; feature-first as in stage 1)
```
auth/      AuthController, AuthService, RefreshTokenService, RefreshToken (entity), RefreshTokenRepository,
           dto/{RegisterRequest, LoginRequest, RefreshRequest, LogoutRequest, AuthResponse},
           validation/{AuthRules, ValidPassword(+Validator), CodePointLength(+Validator)}
user/      User (entity), UserRepository, UserResponse, MeController (GET /api/v1/me; stage 8 adds /me/usage here)
security/  JwtService, JwtProperties, JwtAuthenticationFilter, RestAuthenticationEntryPoint,
           RestAccessDeniedHandler, AuthenticatedUser (record(UUID id)), PasswordConfig (BCrypt bean)
config/    SecurityConfig (rewritten), OpenApiConfig (+bearerAuth), DatabaseProperties (AC4.2), existing others
common/error/ ErrorCode (enum), ApiException (+ subclasses), GlobalExceptionHandler (extended)
```
New dependencies (the builder confirms current versions on Maven Central and records them):
- `io.jsonwebtoken:jjwt-api` (compile), plus `jjwt-impl` and `jjwt-jackson` (runtime), latest 0.12.x/0.13.x. Why jjwt over Nimbus/oauth2-resource-server: it throws a distinct `ExpiredJwtException` (clean `TOKEN_EXPIRED` mapping with no matching on error-description strings), it has a `clock(...)` hook for tests, and it enforces ≥ 256-bit HMAC keys.
- Test scope: `org.springframework.boot:spring-boot-testcontainers`, `org.testcontainers:junit-jupiter`, `org.testcontainers:postgresql` (Boot-managed versions). Docker Engine 29+ needs a Testcontainers release that supports API ≥ 1.44. If you see "client version ... is too old", override the version and record why.

### 5.2 Access token (JWT)
- HS256. Key = `Keys.hmacShaKeyFor(secret.getBytes(UTF_8))`, built once.
- Claims: `sub` (user UUID), `iat`, `exp = iat + 15 min` (`voxa.jwt.access-token-ttl`, default `PT15M`, env `JWT_ACCESS_TOKEN_TTL`), `type = "access"`. No email or name (PII minimization).
- Parse with `Jwts.parser().verifyWith(key).clock(() -> Date.from(clock.instant())).build().parseSignedClaims(...)`. Unsigned (`alg: none`) tokens are rejected by default. Then require `type == "access"` and a UUID `sub`. Zero clock skew, because the same server issues and verifies.
- Result: `Valid(UUID)`, `Expired`, or `Invalid`. The token and the parse exception text are never logged.

### 5.3 Refresh tokens (`RefreshTokenService`, injected `Clock` and `SecureRandom`)
- **Issue**: 32 random bytes → base64url without padding (43 chars), returned once to the client. Store `hex(SHA-256(token))`, `expires_at = now + 30 d` (`voxa.jwt.refresh-token-ttl`, default `P30D`, env `JWT_REFRESH_TOKEN_TTL`), and `revoked = false`. SHA-256 rather than BCrypt: the token is high-entropy, so it needs no slow hash, and it must be looked up by an exact indexed match.
- **Rotate**: one `@Transactional(noRollbackFor = TokenInvalidException.class)` method. This rollback rule is required so the reuse revocation commits.
  1. Find the row by hash. If none, `TOKEN_INVALID`.
  2. If `revoked`, it is **reuse**: run `revokeAllForUser(userId)` (`UPDATE ... SET revoked = true WHERE user_id = ? AND revoked = false`), log a WARN with the user id, then `TOKEN_INVALID`.
  3. If `expires_at <= now`, `TOKEN_EXPIRED`.
  4. Otherwise run the atomic conditional update `UPDATE refresh_tokens SET revoked = true WHERE id = ? AND revoked = false`. If 0 rows change, a concurrent request rotated it first, so handle it as reuse (step 2).
  5. Issue a new refresh token and an access token for the same user.
- **Logout**: the same conditional update by hash. It ignores unknown, revoked and expired tokens and never runs reuse detection.
- Known trade-off (documented in README "Security decisions" notes): there is no grace window. If a client loses the refresh response and retries with the old token, all of that user's sessions end. Client single-flight (AC2c) keeps this rare.

### 5.4 `AuthService`
- **register**:
  1. If `existsByLowerEmail`, throw `EMAIL_TAKEN`.
  2. Encode the password and `saveAndFlush`. A `DataIntegrityViolationException` on `ux_users_email_lower` becomes `EMAIL_TAKEN`.
  3. Issue tokens.
- **login**:
  1. Look up the normalized email.
  2. If the user is missing, call `passwordEncoder.matches(raw, DUMMY_HASH)`, then throw `INVALID_CREDENTIALS`. `DUMMY_HASH` is encoded once at startup with the same encoder.
  3. If `matches` is false, throw `INVALID_CREDENTIALS`.
  4. Otherwise issue tokens.
  5. A password over 72 bytes throws `INVALID_CREDENTIALS` only **after** the dummy comparison, so timing stays similar.
- `PasswordConfig`: `new BCryptPasswordEncoder(12)` (OWASP minimum work factor is 10; 12 costs about 0.2-0.3 s per hash. Record the measured time in build.md).
- Never log emails, passwords or tokens. A failed login logs at DEBUG with no identifiers.
- Account lockout (`security.md` rule "lock after 5 failed attempts") is **deferred** to stage 8 rate limiting. Per-account lockout here would let anyone lock out any user, and a distinct lockout response would reveal that the email exists.

### 5.5 `SecurityConfig` (one `SecurityFilterChain` bean)
- `csrf` disabled: stateless bearer tokens, no cookies. `httpBasic`, `formLogin` and `logout` disabled. `SessionCreationPolicy.STATELESS`. `requestCache` disabled.
- `cors(withDefaults())` keeps the stage-1 `DevCorsConfig` (`@Profile("dev")`, `/api/**`). Prod has no CORS mapping.
- `permitAll`:
  - `POST /api/v1/auth/**`
  - `GET /api/v1/health`
  - `/v3/api-docs/**`, `/v3/api-docs.yaml`, `/swagger-ui/**`, `/swagger-ui.html`
  - `/error`, so container error forwards are not masked as 401
  - `OPTIONS /**` in dev only, if preflight needs it
- `anyRequest().authenticated()`.
- `JwtAuthenticationFilter extends OncePerRequestFilter` is created **inside `SecurityConfig`, not as a `@Component`**, so Boot does not also register it as a servlet filter and run it twice. It is added before `UsernamePasswordAuthenticationFilter`. Behaviour:
  - No `Authorization` header: continue.
  - `Bearer <jwt>` valid: set an authenticated token with an `AuthenticatedUser(id)` principal and no authorities.
  - Expired, invalid, or a non-Bearer scheme: clear the context, set request attribute `voxa.auth.error = TOKEN_EXPIRED | TOKEN_INVALID`, and **continue**. Public endpoints therefore still work.
  - The filter never writes a response.
- `RestAuthenticationEntryPoint`: 401 JSON, using `voxa.auth.error` when set and `UNAUTHORIZED` otherwise, plus the `WWW-Authenticate` header (§3.3).
- `MeController` loads the user by principal id. If the user is missing, it returns 401 `TOKEN_INVALID`.

### 5.6 Configuration and startup validation (AC4.2)
- `application.yml` (common):
  ```yaml
  voxa.jwt:
    secret: ${JWT_SECRET}
    access-token-ttl: ${JWT_ACCESS_TOKEN_TTL:PT15M}
    refresh-token-ttl: ${JWT_REFRESH_TOKEN_TTL:P30D}
  ```
  Also `spring.jpa.properties.hibernate.jdbc.time_zone: UTC`.
- `JwtProperties(@NotBlank String secret, @NotNull Duration accessTokenTtl, @NotNull Duration refreshTokenTtl)` with a class-level constraint. Its messages never include the secret or its length. The rules:
  - The secret must not contain `${`. Spring's lenient placeholder binding can bind the unresolved literal.
  - The secret must be at least 32 UTF-8 bytes.
  - TTLs must be positive.
  - Example message: `JWT_SECRET (voxa.jwt.secret) must be at least 32 bytes (256 bits) for HS256. Generate one with: openssl rand -base64 48`
- Placeholder check, with the active profile taken from `Environment`. A value equal to `change-me-to-a-long-random-string`, or containing `change-me` (case-insensitive), is a placeholder.
  - **prod**: fail with `JWT_SECRET is the .env.example placeholder; the prod profile refuses it.`
  - **dev**: log one WARN, `JWT_SECRET is the .env.example placeholder - local development only.`
- `DatabaseProperties`: `@Validated @ConfigurationProperties("spring.datasource")` with `url`, `username`, `password`. All are `@NotBlank` and must not contain `${`. Messages name the env var, for example `DB_PASSWORD is not set (spring.datasource.password). Outside docker compose, export it (see .env.example).` The builder confirms, with one manual run, that this check fires **before** the DataSource or Flyway tries to connect. If it does not, move the same checks into an `ApplicationListener<ApplicationEnvironmentPreparedEvent>` registered in `VoxaApplication.main`, and note it in build.md.
- Remaining risk, kept on the pre-deployment list: the default profile is still `dev`. A deployment that forgets `SPRING_PROFILES_ACTIVE=prod` would accept the placeholder secret.

### 5.7 `GlobalExceptionHandler` changes
- Add an `ApiException` handler: status and code come from `ErrorCode`, and 401s get `WWW-Authenticate`.
- Change the `ConstraintViolation` message to use the **leaf** node name of the property path (AC4.6).
- Keep the stage-1 status mapping for built-in MVC exceptions.

## 6. Mobile Design

### 6.1 Packages
- Add `flutter_secure_storage`, the latest version compatible with Flutter 3.50.2 and minSdk 24. Record the version and source in build.md.
- No codegen, Retrofit or GetIt.
- `mocktail` as a dev dependency only if provider overrides and hand-written fakes are not enough.

### 6.2 Files (new unless marked; one class or concern per file)
```
lib/core/error/app_exception.dart          (edit) ServerException gains `final String? code`
lib/core/error/api_error_codes.dart        code constants + friendly-message map (§6.6)
lib/core/validation/auth_rules.dart        constants + EMAIL_PATTERN (mirror of AuthRules.java)
lib/core/validation/auth_validators.dart   pure String? validators (email, newPassword, loginPassword, displayName)
lib/core/storage/token_storage.dart        abstract: readAccessToken/readRefreshToken/saveTokens/clear
lib/core/storage/secure_token_storage.dart flutter_secure_storage impl (§6.4)
lib/core/auth/session_events.dart          broadcast Stream<void> "session ended" (interceptor → auth state)
lib/core/router/app_routes.dart            (edit) splash '/', login '/login', register '/register', home '/home'
lib/core/router/app_router.dart            (edit) redirect guard (§6.5)
lib/core/di/providers.dart                 (edit) all new providers; impls constructed only here
lib/data/api/api_endpoints.dart            (edit) register, login, refresh, logout, me
lib/data/api/api_call.dart                 shared DioException → AppException unwrap (stage-1 note: extract now)
lib/data/api/auth_interceptor.dart         §6.3
lib/data/api/dio_factory.dart              (edit) body-less debug logger; create(...) + createRefreshClient(...)
lib/data/api/error_interceptor.dart        (edit) parse `code`; friendly message per code
lib/data/api/web_services.dart             (edit) register/login/refresh/logout/getMe; /me marked requiresAuth
lib/data/dto/{auth_response,user,login_request,register_request,refresh_token_request}_dto.dart
lib/data/mappers/{user,auth_session,auth_request}_mapper.dart
lib/data/data_sources/auth_remote_data_source{,_impl}.dart
lib/data/repositories/auth_repo_impl.dart  saves/clears tokens via TokenStorage; returns User
lib/domain/models/{user,auth_session,login_request,register_request}.dart   (AuthSession = user + token pair; never reaches presentation)
lib/domain/repositories/auth_repo.dart     register, login, logout, getCurrentUser, hasStoredSession
lib/domain/use_cases/{register,login,logout,get_current_user,has_stored_session}_use_case.dart
lib/presentation/providers/auth_state_notifier.dart   app-wide AuthState (§6.5)
lib/presentation/providers/splash_view_model.dart     (edit) health → restore session; AsyncValue.guard
lib/presentation/providers/{login,register}_view_model.dart
lib/presentation/screens/{login,register,home}_screen.dart; splash_screen.dart (edit)
lib/presentation/widgets/password_field.dart          shared by login + register (show/hide toggle, semantic labels)
lib/presentation/widgets/form_error_banner.dart       shared form-level error (Semantics liveRegion)
```

### 6.3 `AuthInterceptor` (in `data/api`; order on the main Dio: **auth → error → logger**)
- **onRequest**: only when `options.extra['requiresAuth'] == true` does it set `Authorization: Bearer <access>` from `TokenStorage`. Public requests get no header.
- **onError**: acts only if all of these hold: status 401, `requiresAuth`, not `retried`, and the path is not under `/api/v1/auth/`.
  - `code == TOKEN_EXPIRED`: `await _refreshOnce()`. This is a single shared `Future<RefreshOutcome>?`, set to `null` in `finally`.
    - Before starting a refresh, compare the token the failed request sent with the stored one. If they differ, skip the refresh and replay.
    - Refresh uses the **refresh Dio**: same `BaseOptions`, `ErrorInterceptor`, body-less debug logger, **no `AuthInterceptor`**.
    - On success: `saveTokens`, then replay with `extra['retried'] = true` and the new header via the main `dio.fetch`, then `handler.resolve(response)`. A failed replay is passed on as its own error.
    - Rejected (401/400): `clear()`, emit **one** session-ended event per failed refresh, `handler.next(err)`.
    - Transport failure: keep the tokens and pass the error on, which becomes a `NetworkException`.
  - Any other 401 code: `clear()`, emit the event, `handler.next(err)`.
- No tokens or bodies are logged anywhere in this class.

### 6.4 Token storage
- Keys `voxa.accessToken` and `voxa.refreshToken`. iOS `KeychainAccessibility.first_unlock_this_device`, so tokens are not migrated to other devices. Android uses the package's current recommended secure option; check the package README and record it.
- A read that throws (for example, Keystore keys lost after a backup restore) is caught. The impl clears storage and returns `null`, which means no session, instead of crashing the splash.
- Session presence = a refresh token is stored.

### 6.5 Auth state and routing
- `AuthState` is sealed: `AuthUnknown` (initial), `Authenticated(User user)`, `Unauthenticated({bool sessionEnded = false})`.
- `AuthStateNotifier extends Notifier<AuthState>`:
  - `build()` listens to `SessionEvents` and sets `Unauthenticated(sessionEnded: true)`.
  - Methods: `setAuthenticated(User)`, `setUnauthenticated()`, and `logout()`. `logout()` calls `LogoutUseCase`, clears the tokens even if that call fails, then sets `Unauthenticated()`.
- `SplashViewModel` (`AsyncNotifier<void>`, auto-retry off as in stage 1): health use case → `HasStoredSessionUseCase` → `GetCurrentUserUseCase`. It then sets the auth state. Errors become `AsyncError`, shown by the existing error + Retry view.
- `LoginViewModel` and `RegisterViewModel` (`NotifierProvider.autoDispose`, state `AsyncValue<void>`):
  - `submit(...)` returns at once while loading (double-tap guard).
  - It uses `AsyncValue.guard`. On success it calls `authStateNotifier.setAuthenticated(user)`. They depend only on use cases plus the auth notifier.
- `appRouterProvider`:
  - Builds **one** `GoRouter` with `refreshListenable`, a `ChangeNotifier` fed by `ref.listen(authStateProvider, ...)`. Do **not** `ref.watch` the auth state there, because that recreates the router.
  - `redirect` reads the state with `ref.read`:

| State | At | Redirect |
|---|---|---|
| `AuthUnknown` | anything but `/` | `/` |
| `Unauthenticated` | `/`, `/home` | `/login` |
| `Authenticated` | `/`, `/login`, `/register` | `/home` |

### 6.6 UI text and error map
- **Login**: heading `Voxa`; fields `Email` and `Password`; button `Log in`; link `Don't have an account? Sign up`.
- **Register**: fields `Name`, `Email` and `Password`; button `Create account`; link `Already have an account? Log in`.
- **Home**: `Hi, <displayName>` and `Log out`.
- Forms: `AutofillGroup` with hints `email`, `password`, `newPassword` and `name`; `textInputAction` next/done; validate on submit, then `AutovalidateMode.onUserInteraction`.
- Theme roles only. Spacing comes from shared constants; move stage-1 `_Spacing` to `core/theme/app_spacing.dart` now that several screens use it.

| Source | Shown as |
|---|---|
| Validators | inline: `Enter your email` / `Enter a valid email address` / `Email is too long` / `Enter your password` / `Use at least 8 characters` / `Use at most 72 bytes - try a shorter password` / `Include at least one letter` / `Include at least one number` / `Enter your name` / `Name must be 2-50 characters` |
| `EMAIL_TAKEN` | inline on Email: `An account with this email already exists.` |
| `INVALID_CREDENTIALS` | form banner: `Email or password is incorrect.` |
| `VALIDATION_ERROR` | form banner: `Some details are not valid. Please check and try again.` |
| `TOKEN_EXPIRED` / `TOKEN_INVALID` / `UNAUTHORIZED` | `Your session has ended. Please log in again.` (Login banner after AC2e) |
| `NetworkException` | existing stage-1 messages (unreachable / timeout) |
| anything else | `Something went wrong. Please try again.`, never raw text |

`ErrorInterceptor` fills `ServerException.code` and puts the mapped friendly text in `message`. Unknown codes fall back to the backend `message`, then to generic text.

## 7. Test Plan

### 7.1 Backend (`backend/src/test/java/com/omar/voxa/...`)
| Class | Kind | Asserts |
|---|---|---|
| `security/JwtServiceTest` | unit, fixed clock at a whole second | claims `sub`/`iat`/`exp`/`type`; `exp - iat == 900 s`; valid → `Valid(id)`; at `exp + 1 s` → `Expired`; tampered payload, other secret, `alg:none`, `type:"refresh"`, garbage, empty → `Invalid` |
| `auth/RefreshTokenServiceTest` | unit (Mockito repo, fixed clock) | issue stores a 64-hex hash ≠ raw token, 43-char base64url token, `expires_at = now + 30 d`; rotate: old revoked, new saved, pair returned; unknown → `TokenInvalid`; expired → `TokenExpired`; **revoked → `revokeAllForUser(userId)` then `TokenInvalid`**; conditional update returns 0 → treated as reuse; logout revokes by hash; logout unknown/revoked → no reuse handling |
| `auth/AuthServiceTest` | unit | register normalizes email/name, encodes password, never stores raw; exists → `EmailTaken`; `DataIntegrityViolationException` → `EmailTaken`; login OK; unknown email → `InvalidCredentials` **and `matches(raw, DUMMY_HASH)` was called**; wrong password → same exception type and message; > 72-byte password → `InvalidCredentials`, encoder not given > 72 bytes |
| `auth/AuthValidationTest` | unit (`Validator`) | the §3.4 mirror cases on the request records; messages never contain the input value |
| `auth/AuthControllerTest` | `@WebMvcTest(AuthController)` + real security chain (`@MockitoBean AuthService`) | per endpoint: success status and JSON shape; each 400 case from AC1b/1d/1h/1j with leaf field names; 409 `EMAIL_TAKEN`; 401 `INVALID_CREDENTIALS`, `TOKEN_EXPIRED`, `TOKEN_INVALID` with `WWW-Authenticate`; logout 204; works with no header **and** with a garbage `Authorization` header; response body never contains the submitted password |
| `user/MeControllerTest` | `@WebMvcTest(MeController)` + real `JwtService` (test secret, fixed clock) | 200 `UserResponse`; 401 `UNAUTHORIZED` (no header); `TOKEN_EXPIRED` (token minted 16 min before the clock); `TOKEN_INVALID` (bad signature, `Basic xyz`, a refresh-token string); missing user → `TOKEN_INVALID`; header values as in §3.3 |
| `config/JwtPropertiesValidationTest` | `ApplicationContextRunner` | blank, `${JWT_SECRET}` literal, and 31 bytes all fail in dev and prod with the documented messages (no secret in the message); 32 bytes pass; placeholder fails in prod and passes in dev with the WARN (`OutputCaptureExtension`) |
| `config/DatabasePropertiesValidationTest` | `ApplicationContextRunner` | each missing or unresolved DB variable fails with the env-var-naming message |
| `common/error/GlobalExceptionHandlerTest` | (edit) | anonymous unknown path → 401 `UNAUTHORIZED`; authenticated unknown path → 404; 405 and 500 cases now authenticated; `ConstraintViolation` → leaf name |
| `health/HealthControllerTest` | (unchanged intent) | still 200 with no token |
| `SchemaMigrationIntegrationTest` | `@SpringBootTest` + Testcontainers | context starts (`ddl-auto: validate`); `flyway_schema_history` has versions 1 and 2 with `success = t`; `pg_indexes` has `ux_users_email_lower` and `ix_refresh_tokens_user_id`; `information_schema` types are `timestamp with time zone` / `uuid`; inserting `A@x.io` then `a@x.io` violates the unique index; deleting a user cascades to its tokens |
| `AuthFlowIntegrationTest` | `@SpringBootTest(RANDOM_PORT)` + Testcontainers + HTTP client | register (201) → second register with different case → 409 → login with upper-case email (200) → `/me` (200) → refresh R1 → R2 (200) → **refresh R1 again → 401 `TOKEN_INVALID` and every token row of the user is revoked in the DB (reuse revocation committed)** → refresh R2 → 401 → login → R3 → logout R3 → 204 → logout R3 again → 204 → refresh R3 → 401; `token_hash` values are 64-hex and none equals a raw token; `/v3/api-docs` is 200 anonymously and contains `bearerAuth` |

- Testcontainers setup: one `static` `PostgreSQLContainer<>("postgres:16-alpine")` with `@ServiceConnection`, in a shared abstract base class, so both integration classes reuse one container. Do **not** use `disabledWithoutDocker`: a missing Docker must fail loudly so CI can never skip the test silently.
- Test secret: a fixed ≥ 32-byte string defined in test code or `@TestPropertySource`, labelled test-only. No `src/test/resources/application.yml`, which would shadow the main one.
- A shared test config (for example `@Import(SecurityTestConfig.class)`) gives every `@WebMvcTest` the real chain, a fixed `Clock`, and the `UserDetailsServiceAutoConfiguration` exclusion from stage 1.
- Naming: the `*IntegrationTest` classes run under Surefire in `./mvnw test` and `verify`. No Failsafe split.

### 7.2 Mobile (`mobile/test/...`)
| File | Asserts |
|---|---|
| `data/api/auth_interceptor_test.dart` | real `Dio` + stub adapters (main and refresh) + in-memory `TokenStorage`. Cases: header only on `requiresAuth`; 401 `TOKEN_EXPIRED` → 1 refresh, replay with new token, caller gets 200, storage updated; **3 concurrent 401s → exactly 1 refresh (refresh held open with a `Completer`), 3 replays succeed**; late 401 with stale token → replay, no refresh; replay 401 again → no second refresh; refresh 401 → tokens cleared, exactly 1 session event for 3 waiters, callers get `ServerException(code)`; 401 `TOKEN_INVALID` on a protected call → no refresh, cleared, event; 401 on `/auth/login` → no refresh, no clear; refresh connection error → tokens kept, no event, `NetworkException` |
| `data/api/dio_logging_test.dart` | AC4.1: captured `logPrint` output contains no password, tokens, `Bearer`, or body keys |
| `data/api/error_interceptor_test.dart` (or extend the existing data-source test) | `code` parsed into `ServerException.code`; friendly message per code; unknown code → backend message |
| `data/data_sources/auth_remote_data_source_impl_test.dart` | DTO parsing + mapper for `AuthResponse`/`UserResponse`; missing fields → `ServerException.invalidResponse`; request JSON keys exact |
| `data/repositories/auth_repo_impl_test.dart` | login/register save tokens; logout clears even when the remote fails; `hasStoredSession` |
| `core/storage/secure_token_storage_test.dart` | save/read/clear via `FlutterSecureStorage.setMockInitialValues`; read failure → cleared + `null` |
| `core/validation/auth_validators_test.dart` | the §3.4 mirror table |
| `presentation/login_screen_test.dart` | empty submit → inline `Enter your email` / `Enter your password` and no use-case call; invalid email message; pending submit → progress indicator + disabled button, second tap does not call again; `INVALID_CREDENTIALS` → banner text; network error → network message; non-`AppException` → generic text; success → `Hi, Omar` |
| `presentation/register_screen_test.dart` | each password/name rule message; `EMAIL_TAKEN` inline on Email; success → Home |
| `presentation/splash_screen_test.dart` | (edit) health fail → error + Retry (stage-1 cases kept); healthy + no token → Login; healthy + token + `/me` OK → `Hi, <name>`; `/me` network error → error + Retry, tokens kept; **AC4.3: retry throwing `StateError` → error view, not spinner** |
| `presentation/home_screen_test.dart` | `Hi, <displayName>`; `Log out` → logout called, storage cleared, Login shown |
| `core/router/app_router_test.dart` | redirect table from §6.5, plus a session-ended event → Login with banner |

Fakes come in through `ProviderScope` overrides (`tokenStorageProvider`, `authRepoProvider`, `healthRepoProvider`). There is no real network and no platform channel except the secure-storage mock.

### 7.3 Where tests run (record each in build.md)
- Local backend, inside the JDK 21 image with Docker access:
  `MSYS_NO_PATHCONV=1 docker run --rm -v "$(pwd -W)/backend:/app" -v voxa-m2:/root/.m2 -v //var/run/docker.sock:/var/run/docker.sock -e TESTCONTAINERS_HOST_OVERRIDE=host.docker.internal -w /app maven:3.9-eclipse-temurin-21 ./mvnw -B test`
  (fallback in AC5a).
- Local mobile: the AC5b commands.
- GitHub CI (`.github/workflows/ci.yml`):
  - Change the backend job to `runs-on: ubuntu-latest` + `actions/setup-java` (temurin 21) + `./mvnw -B verify` (cache `~/.m2`). Docker is native on the runner, so Testcontainers works without socket plumbing. The Dockerfile keeps the `maven:3.9-eclipse-temurin-21` build stage.
  - If the builder keeps the container job instead, the integration tests must provably run there. Record which option was chosen.
  - Mobile job unchanged (Flutter 3.50.2).

### 7.4 End-to-end evidence (pasted into build.md)
1. `docker compose up -d --build` with `.env` from `.env.example`. Flyway log shows V2 applied. `\d users` and `\d refresh_tokens` output.
2. curl the full flow: register, login, `/me` with bearer, refresh, replay of the old refresh (401 `TOKEN_INVALID`), the newest refresh now rejected, login, logout 204. Show `select user_id, revoked, expires_at from refresh_tokens` after the reuse.
3. `/me` with no header, a garbage token, and an expired token (backend run with `JWT_ACCESS_TOKEN_TTL=PT5S`). Show status, body and `WWW-Authenticate`.
4. Swagger UI: the Authorize button with the access token, `/me` 200 (screenshot optional).
5. Startup refusal: prod profile + placeholder secret, a 20-byte secret, and a missing `DB_PASSWORD`. Paste each log line.
6. Log hygiene, each must return 0:
   - grep backend container logs and the Maven test output for the test password, `eyJ`, every raw refresh token printed in step 2, `JWT_SECRET`'s value, and `Bearer `
   - same grep over `flutter test` output
   - `grep -rnE "print\(|debugPrint\(" mobile/lib`
7. Emulator flows AC1s and AC2h with screenshots in `evidence/`, or **UNVERIFIED - pending Gradle/emulator** with the exact manual steps.

## 8. Docs and Config
- `docs/openapi.yaml`: re-export from `/v3/api-docs.yaml` after the final backend change and diff it against the live doc. It must show the five new operations, the `bearerAuth` scheme, the request/response schemas, and the error responses.
- `README.md`:
  - Stage table: stage 2 → Done.
  - Env-var table: `JWT_SECRET`, at least 32 bytes, generate with `openssl rand -base64 48`, placeholder accepted only in dev and refused by prod. Optional `JWT_ACCESS_TOKEN_TTL` / `JWT_REFRESH_TOKEN_TTL`.
  - A short "Auth" section: endpoint list, curl example, the token lifetimes and the rotation/reuse rule in two sentences.
  - Tests section: the Testcontainers Docker requirement and the socket-mount command.
  - A "Pending before release" list: account deletion, privacy policy/Data Safety, expired-token cleanup job, rate limiting (stage 8).
- `.env.example`: update the `JWT_SECRET` comment (dev-only placeholder, prod refuses it, how to generate one). Keep the value, so zero-edit dev keeps working.
- `docker-compose.yml`: no change required. Optionally pass `JWT_ACCESS_TOKEN_TTL` through with an empty default.

## 9. Store Compliance

**Checked now** (CHANGES only for these):
- No new permissions on Android or iOS. `flutter_secure_storage` needs none.
- Cleartext is still debug-manifest only.
- Tokens are only in Keychain/Keystore-backed secure storage.
- No password or token in any log (AC6b).
- Sign-in is email/password only, with no third-party providers. The `store-app-store.md` "Sign in with Apple if other sign-ins offered" rule therefore does not trigger. Unverified seed: confirm the wording against Apple guideline 4.8.
- Sign-in is required because every feature (history, AI quota) is per-user. This is the justification against "sign-in not required unless core" (both store files).

**Pending (record in build.md; not CHANGES)**:
- **In-app account deletion required before release (App Store + Play)**. Schedule it for a later stage (proposed: stage 8 Profile screen, with `DELETE /api/v1/me` cascading via the FK). Play also expects a web-accessible deletion request link; confirm on the official Play account-deletion policy page when it is implemented.
- Privacy policy, Data Safety and App Privacy declarations: email and name are now collected.
- App Review demo account.
- Rate limiting / brute-force protection (stage 8).
- Expired refresh-token cleanup.
- HTTPS for release builds (pre-deployment).

## 10. Out of Scope
- Stages 3-9: conversations and Home list, Gemini chat, STT/TTS, SSE, images/`/assist`/Gallery, rate limiting/usage/Profile, full README and polish.
- Also out of scope:
  - password reset, email verification, change password or email, account deletion (pending, §9)
  - social sign-in, biometrics, remember-me options
  - refresh grace window, token families, a device/session list, expired-token purge job
  - roles and authorities
  - iOS build/run (Windows host)
  - release signing
  - prod Swagger lockdown, required-profile enforcement, TLS (pre-deployment list)

## 11. Applicable Knowledge Rules
The knowledge files are unverified seeds. Cite them and judge them on substance. Only the Toolchain Baseline section of `flutter-conventions.md` was verified against the toolchain.

| Rule | Applied as |
|---|---|
| `security.md` Store passwords using strong hashing | BCrypt(12) (§5.4) |
| `security.md` Never log passwords, tokens, API keys | AC4.1, AC6b, §5.2/5.3 log rules |
| `security.md` Validate and sanitize all user input; Reject before accepting | §3.4 on the backend, mirrored in the app |
| `security.md` Check authorization on every request | `anyRequest().authenticated()`, stateless filter |
| `security.md` Use CSRF tokens | **N/A**: bearer tokens and no cookies, so CSRF is disabled (§5.5) |
| `security.md` Account lockout after 5 attempts | **Deferred** to stage 8 rate limiting (§5.4 reason) |
| `security.md` Never commit secrets; Rotate secrets | no secret defaults; placeholder refused in prod; rotating `JWT_SECRET` invalidates access tokens only (documented) |
| `security.md` Use HTTPS | release HTTPS still pending (pre-deployment) |
| `database.md` Add constraints; Index WHERE columns; Every schema change is a migration | §4 (unique/check/FK, `lower(email)` + `user_id` indexes, V2) |
| `database.md` Use appropriate data types (BIGINT ids) | `timestamptz`; **deviation**: `users.id uuid` (§4) |
| `database.md` Migrations are reversible | **N/A** for Flyway Community; forward-only with fix-forward V3+ (decision item 5) |
| `database.md` Use transactions for multi-step operations | rotation in one transaction with `noRollbackFor` (§5.3) |
| `database.md` Never store raw passwords; never log PII | BCrypt; emails never logged |
| `swe-conventions.md` HTTP status codes are correct; Typed exceptions; Never swallow exceptions | §3.3, `ApiException`, `AppException` + code |
| `swe-conventions.md` Layered architecture; DI; Mock external deps; Test all paths | §5.1, §6.2, §7 |
| `swe-conventions.md` API responses `data`/`error` envelope | **Overridden** by voxa-spec `{code,message,timestamp}` + plain DTOs (as in stage 1) |
| `swe-conventions.md` README current | §8 |
| `flutter-conventions.md` Toolchain baseline (3.50.2, `material_ui` import) | all Dart files, CI pin |
| `flutter-conventions.md` MVVM + Clean Architecture; use cases; screens without logic; design tokens | §6.2; validators in `core/validation`; theme roles |
| `flutter-conventions.md` Cubit / BlocBuilder / sealed states | **Replaced** by Riverpod `Notifier`/`AsyncNotifier`, `ref.watch`/`ref.listen`, sealed `AuthState` (SKILL.md §12) |
| SKILL.md §9 Authentication headers; §17 anti-patterns (refresh recursion, parallel refreshes, infinite retry, auth header on public endpoints) | §6.3 |
| SKILL.md §8 Errors (translate once, shared helper in core/data) | `api_call.dart`, `ErrorInterceptor` |
| `store-google-play.md` / `store-app-store.md` In-app account deletion; Privacy policy; Data Safety / App Privacy; Sign-in rules; Permissions only when needed | §9 (pending vs checked) |
| `backend-performance.md` Connection pooling | default Hikari; no tuning needed |

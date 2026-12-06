VERDICT: PASS

# Security Review - 002-voxa-auth, round 1

Scope: `git diff main...HEAD` on `factory/002-voxa-auth` (12 commits), spec.md, request.md, build.md, `knowledge/security.md` (unverified seeds, judged on substance), and carry-forward items 1-2 from `factory/001-voxa-scaffold/decision.md`. This was a read-only review: no builds or tests were run.

## Findings

No blocking issues. The stage-2 auth implementation does what the spec asks. Each focus area I checked is listed below, followed by low-severity hardening notes.

### Verified

**JWT (access token)**
- `security/JwtService.java:36` builds the key once with `Keys.hmacShaKeyFor(secret UTF-8)`. `:53` signs explicitly with `Jwts.SIG.HS256`.
- The parser (`:40-43`) uses `verifyWith(SecretKey)` plus `parseSignedClaims`. jjwt 0.13.0 has `unsecured()` off by default, so `alg:none` is rejected. A `SecretKey` cannot verify RS/ES/PS algorithms, so RSA/HMAC key confusion is not possible. JWE input is rejected by `parseSignedClaims`.
- `:63` requires `type == "access"` and a non-null subject. `:66` requires a UUID subject: `IllegalArgumentException` and `RequiredTypeException` both map to `Invalid` (`:69`).
- `ExpiredJwtException` maps to `Expired` (`:67`). The parser uses the injected clock with zero skew. Neither the token nor the parser message is logged.
- Tests cover these cases: `JwtServiceTest` (alg:none `:93`, other type `:102`, missing type or non-UUID subject `:115`, other secret `:86`, tamper `:76`, expiry boundary `:66`).

**Secret validation (carry-forward 2: done)**
- `JwtProperties` is a `@Validated` record with a class-level `@ValidJwtProperties`, so Boot's failure report never prints the rejected value. `toString` masks the secret (`JwtProperties.java:28`).
- `JwtPropertiesValidator.java:30-36` rejects:
  - a blank secret
  - the unresolved `${...}` literal
  - a secret shorter than 32 UTF-8 bytes
  - TTLs that are not positive
- `JwtSecretPolicy.java:32-44` handles the placeholder by profile. It refuses it in prod, and also in any profile that is not dev (fail closed). In dev it logs one WARN without the value. The policy runs in the `JwtService` constructor, so it always runs.
- DB variables get env-var-named messages (`DatabasePropertiesValidator`), and the DataSource depends on that check (`DatabaseConfig.java:274-284`).

**Refresh tokens**
- `RefreshTokenService.java:53-56` creates 32 bytes from an injected `SecureRandom`, encodes them as base64url (43 characters), and stores only the hex SHA-256 (`:99-105`). The schema enforces the hash length and uniqueness (`V2:19-20`).
- Rotation (`:68-83`) runs as one `@Transactional(noRollbackFor = TokenInvalidException.class)` method:
  - A revoked token is treated as reuse and triggers `revokeAllForUser`.
  - An expired token gives `TOKEN_EXPIRED`.
  - Otherwise it runs the atomic `UPDATE ... WHERE id = ? AND revoked = false` (`RefreshTokenRepository.java:19-21`). If 0 rows change, that is treated as reuse.
- Under Postgres READ COMMITTED, the second of two concurrent updates waits on the row lock and then re-checks the WHERE clause. It sees 0 rows, so the race cannot hand out two token pairs.
- The reuse revocation commits even though the request fails. `AuthFlowIntegrationTest:137-144` proves this against real Postgres.
- The WARN log contains only the user id (`:94`).
- Logout (`:86-89`, repo `:24-27`) is a conditional revoke by hash and never runs reuse detection.

**Passwords and login**
- BCrypt cost 12 (`PasswordConfig.java:17`).
- Spring Boot 3.5.16 brings Spring Security 6.5.x, which includes the CVE-2025-22228 fix (BCrypt input over 72 bytes).
- Register enforces at most 72 UTF-8 bytes, at least 8 code points, a letter and a digit (`ValidPasswordValidator.java:54-65`). Messages never echo the input.
- Login (`AuthService.java:82-91`) handles unknown users and over-long passwords the same way. Both run one BCrypt `matches` against a `dummyHash` encoded at startup with the same encoder, then throw the same `InvalidCredentialsException`. The encoder never receives more than 72 bytes. The response body comes only from `ErrorCode`, so it is byte-identical. build.md records timings of 534 ms and 590 ms.
- A failed login logs only `"Login failed"` at DEBUG level.

**SecurityFilterChain** (`config/SecurityConfig.java:44-65`)
- `permitAll` covers exactly the spec §5.5 paths: `POST /api/v1/auth/**`, `GET /api/v1/health`, the four Swagger paths and `/error`. Everything else uses `anyRequest().authenticated()`.
- CSRF is off with a comment explaining why (bearer header, no cookies). Sessions are `STATELESS`. `requestCache`, `httpBasic`, `formLogin` and `logout` are disabled.
- CORS comes only from `DevCorsConfig`, which is `@Profile("dev")`. It has no `allowCredentials`.
- The JWT filter is not a bean, so it runs once. It never writes a response. It clears the context on a bad token and records `TOKEN_EXPIRED` or `TOKEN_INVALID` (`JwtAuthenticationFilter.java:48-70`). Public endpoints therefore ignore bad headers.
- The entry point writes the JSON error body plus `WWW-Authenticate`. `/me` for a deleted user gives `TOKEN_INVALID` (`UserService.java:26-28`).
- Spring Security's default headers are left on, including `Cache-Control: no-store` on token responses.
- `server.error.include-*` stays at never/false.

**Logging hygiene (carry-forward 1: done)**
- Backend:
  - Every request DTO, `AuthResponse`, `User`, `UserResponse`, `RefreshToken` and `DatabaseProperties` overrides `toString` to mask sensitive fields.
  - `GlobalExceptionHandler.java:80` logs only the exception type for 4xx.
  - `ApiException` carries only the code name and captures no stack trace.
  - No SQL or bind-parameter logging is configured.
- Mobile:
  - `dio_factory.dart:61-84` adds the logger only when `kDebugMode`, with header and body logging off. Both the main Dio and the refresh Dio get the same logger.
  - `grep print(|debugPrint(` over `mobile/lib` finds nothing.
  - The DTO and domain `toString` overrides mask the password.
  - `dio_logging_test.dart` asserts the logs contain no password, tokens, `Bearer` or body keys.

**Mobile token handling**
- Tokens are kept only in `flutter_secure_storage` 11.x: Keychain `first_unlock_this_device` on iOS and the default Keystore-backed `AndroidOptions` (`secure_token_storage.dart:302-307`). A failed read clears storage and returns null. There is no `shared_preferences` use.
- The refresh goes through a separate Dio built without `AuthInterceptor` (`dio_factory.dart:48-56`, `providers.dart:254-258`), so it cannot recurse.
- The access token is attached only when `requiresAuth` is set. Requests already marked `retried`, and `/api/v1/auth/*` paths, are never refreshed.
- A refresh answered with 401 or 400, an unusable refresh body, or any other 401 code clears the tokens and emits a session-ended event (`auth_interceptor.dart:152-157, 218-229, 253-257`). Transport failures keep the tokens, as spec AC2f requires.
- Logout clears storage in `finally` (`auth_repo_impl.dart:120-122`).
- No Android or iOS manifest changes. Cleartext traffic is still allowed only in the debug manifest.

**Secrets in git**
- I scanned `git log -p main..HEAD` for JWT-shaped strings, secret and password assignments, private keys and cloud API key prefixes. It contains only:
  - the `.env.example` placeholder
  - test-only values (`TestSecrets.JWT_SECRET`, labelled test-only)
  - fake fixture tokens such as `eyJhbGciOiJIUzI1NiJ9.login-access.sig`
- build.md contains no raw refresh tokens and no 40+ character token strings.
- `.env.example` keeps only placeholders, and its comments now describe the dev-only rule.

### Low / informational (non-blocking; follow-up or pre-deployment)

**LOW-1: Verification does not pin HS256 itself.** `JwtService.java:40-43` uses `verifyWith(key)`. jjwt then accepts any HMAC algorithm in the header that the key is strong enough for. The README's `openssl rand -base64 48` gives a 64-byte secret, so HS384 and HS512 tokens signed with the same secret would also verify. This is **not exploitable**: forging any of them needs the secret, `alg:none` is rejected, and asymmetric algorithms cannot verify with a `SecretKey`.
- Optional hardening: after parsing, require `jws.getHeader().getAlgorithm()` to equal `"HS256"`, and add a test for an HS512 token signed with a 64-byte secret.
- Rule: `security.md` (input validation, reject before accepting).

**LOW-2: A database error on registration could put PII in the logs.** `AuthService.java:73` re-throws any constraint violation other than the email unique index. `GlobalExceptionHandler.java:68` then logs the full exception. With pgjdbc's default `logServerErrorDetail=true`, a Postgres check-constraint error includes `Detail: Failing row contains (...)`, which would log the email and `password_hash`. This cannot happen today, because bean validation matches every DB constraint (name length, email length).
- Hardening: set `logServerErrorDetail=false` on the JDBC URL, or log only the constraint name for `DataIntegrityViolationException`.
- Rules: `security.md` "Never log passwords, tokens..."; `database.md` "never log PII".

**INFO-3: Registration reveals whether an email exists.** `POST /auth/register` returns 409 `EMAIL_TAKEN` without running BCrypt when the email exists. Both the status and the timing reveal registered emails. The spec requires this (AC1b) and it is common UX. The mitigation is the stage-8 rate limiting already on the pending list.

**INFO-4: Android auto-backup.** `mobile/android/app/src/main/AndroidManifest.xml` sets neither `allowBackup` nor `dataExtractionRules`, so auto-backup defaults to on. The flutter_secure_storage README recommends excluding its storage from backup. Restored entries cannot be decrypted on a new device; `SecureTokenStorage._read` already handles that safely. Add exclusion rules before release.

**INFO-5: A token revoked by logout still triggers reuse detection on /refresh.** Presenting it to `/refresh` (not `/logout`) revokes all of the user's sessions. This follows spec §5.3, which treats any revoked token as reuse. Only someone who holds a stolen post-logout token can cause it, and the effect is fail-safe (sessions end; no access is granted).

**INFO-6: Pre-deployment items already recorded in spec §5.6 and build.md.**
- The default profile is `dev`, which accepts the placeholder secret with a WARN.
- Swagger is enabled in prod.
- Release builds do not yet require HTTPS.
- There is no rate limiting or lockout yet (stage 8). Deferring per-account lockout is justified in spec §5.4, since it would let anyone lock out any user.
- Expired and revoked tokens are not purged yet.

## Recommendation
PASS. The stage-2 security requirements are met:
- carry-forward items 1 and 2 are done
- the JWT type/expiry/invalid handling, atomic rotation, committed reuse revocation and dummy-hash timing are correct and tested
- there is no credential logging
- tokens are kept only in secure storage, and the refresh client cannot recurse

LOW-1 and LOW-2 are small hardening changes for a follow-up or round 2 if one happens anyway. INFO-3 to INFO-6 belong on the existing pending and pre-deployment lists.

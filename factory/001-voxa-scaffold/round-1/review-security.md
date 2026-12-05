VERDICT: PASS

# Security Review - 001-voxa-scaffold, round 1

Scope: stage 1 only (scaffold + health check). Reviewed `git diff main...HEAD` (commits b378678..c50666f) and `git log -p main..HEAD` on branch `factory/001-voxa-scaffold`. Auth is stage 2, so the permit-all chain is expected and correct for this stage. Rules come from `knowledge/security.md` (unverified seeds). They are cited here, but each finding is judged on its substance.

## Findings

No blocking issues. Every focus area checks out:

### Secrets handling (security.md: "Never commit secrets to version control")
- `.env.example:7-29`: placeholders only. `POSTGRES_PASSWORD=change-me-local-only` and `JWT_SECRET=change-me-to-a-long-random-string` are obvious placeholders. `GEMINI_API_KEY=` is empty.
- `.gitignore:2-4` ignores `.env` and `.env.*` and keeps `.env.example`. `git check-ignore` confirms `.env`, `.env.local`, `backend/.env` and `mobile/.env` are ignored. `mobile/android/.gitignore` covers `key.properties` and `local.properties`. `.claude/settings.local.json` is ignored.
- Tracked files: `git ls-files` shows no `.env`, keystore, `.jks`, `.p12`, `.pem`, `key.properties`, `google-services.json` or `GoogleService-Info.plist`. Only `.env.example` matches.
- History: `git log -p main..HEAD` and `git log --all -p` show no matches for `AIza…`, `sk-…`, `ghp_…`, `AKIA…`, `xox[bp]-`, JWT-like strings or PEM private keys. Every added `password` / `secret` / `api-key` line is either an env reference or one of the placeholders above.
- `application.yml:28,57,66-68`: `${JWT_SECRET}` and `${DB_PASSWORD}` have no default in either profile. `${GEMINI_API_KEY:}` (line 30) defaults to empty, which means "no key" and is not a secret value. That is acceptable. The prod profile also has no defaults for DB host, port, name or user, so it fails fast when they are missing.
- `docker-compose.yml:11-13,38-41`: required secrets use `${VAR:?message}`. Nothing is hardcoded.

### Logging (security.md: "Never log passwords, tokens, API keys, or database credentials")
- `VoxaApplication.java:9` excludes `UserDetailsServiceAutoConfiguration`, so no "generated security password" is logged. The build log grep confirms this.
- Nothing binds the JWT or Gemini properties yet, so they are never resolved or logged.
- `dio_factory.dart:23-32`: `LogInterceptor` is added only when `kDebugMode` is true, with `requestHeader: false` and `responseHeader: false`. Bearer tokens cannot reach logs through headers.

### Error handling / information disclosure
- `GlobalExceptionHandler.java:53-59`: the catch-all logs the exception server-side and returns the fixed text "An unexpected error occurred."
- `GlobalExceptionHandler.java:95-116`: `handleExceptionInternal` writes its own messages and never copies `ex.getMessage()`.
- `application.yml:17-21`: `include-stacktrace: never`, `include-message: never` and `include-exception: false` cover errors that bypass the advice, such as filter-chain errors that reach `/error`.
- `GlobalExceptionHandlerTest.java:75-83` asserts that the 500 response body contains no exception text, no class name and no stack frame.
- Mobile: `splash_screen.dart:50-51` only displays `AppException.message` and shows a generic text for anything else. `toString()` is never shown.

### Filter chain / CORS
- `SecurityConfig.java:24-25`: permit-all is clearly marked with `TODO(stage 2)`. CSRF, httpBasic and formLogin are disabled, and sessions are STATELESS. No session cookies are issued, so disabling CSRF is fine. Spring Security's default security headers stay on.
- `DevCorsConfig.java:12-22`: `@Profile("dev")` only. `allowedOriginPatterns("*")` is not combined with `allowCredentials(true)`, so credentialed cross-origin reads are not possible. The prod profile registers no mappings.

### Dockerfile / compose
- `backend/Dockerfile:19-26`: a multi-stage build with a JRE-only runtime. The container runs as the non-root system user `voxa` with a nologin shell, and `/app/uploads` is owned by that user. No `ENV`, `ARG` or `COPY` puts secrets into the image.
- `backend/.dockerignore` excludes `target/`. The build context is `./backend`, so the root `.env` is never sent to the Docker daemon.
- `docker-compose.yml:15-16`: Postgres is published on `127.0.0.1` only.

### Actuator / Swagger
- Actuator is not a dependency (`backend/pom.xml`), which matches the spec's out-of-scope list.
- Swagger and api-docs are enabled in every profile (`application.yml:37-43`). The spec (§4.2, prod) explicitly says "Swagger stays enabled for now", and the yml comment flags it for review. That is acceptable for stage 1.

### Mobile transport (security.md: "Use HTTPS for all endpoints")
- `android/app/src/debug/AndroidManifest.xml:10` is the only place with `usesCleartextTraffic="true"`. The main and profile manifests have none, and build.md confirms the merged release manifest has no cleartext.
- `ios/Runner/Info.plist` has no `NSAppTransportSecurity` / `NSAllowsArbitraryLoads`.
- `grep -ri gemini mobile/lib` finds nothing. The app never learns about the AI provider.

### CI
- `.github/workflows/ci.yml:7-8` sets `permissions: contents: read`. It uses no secrets and no `pull_request_target`.

## Notes for later stages (not CHANGES)

1. **Stage 2: debug body logging will capture credentials.** `mobile/lib/data/api/dio_factory.dart:28-29` logs request and response bodies with `requestBody: true` and `responseBody: true`. Once `/auth/login`, `/auth/register` and `/auth/refresh` exist, debug logs will contain passwords and access/refresh tokens. security.md says "Never log passwords, tokens… Not even in debug logs." In stage 2, turn off body logging or redact auth paths and fields.
2. **Before deployment: default profile is `dev` (fails open).** `application.yml:7` sets `${SPRING_PROFILES_ACTIVE:dev}` and `docker-compose.yml:35` sets `:-dev`. A deployment that forgets to set the profile gets open CORS and localhost DB defaults. The spec mandates this, and `DB_PASSWORD` still has no default. Before the first real deployment, consider having prod compose/manifests require the profile explicitly (`:?`).
3. **Stage 2: reject placeholder or short JWT secrets.** `JWT_SECRET` is required, but `change-me-to-a-long-random-string` would be accepted. When JWT signing lands, validate at startup: reject the placeholder and require at least 256 bits for HS256.
4. **Before deployment: Swagger in prod.** Disable it in prod or put it behind auth (`application.yml:37-43`). The stage-2 TODO plans to keep Swagger public, so decide this explicitly before any public deploy.
5. **Stage 2: ConstraintViolation messages expose the property path.** `GlobalExceptionHandler.java:46-49` returns `propertyPath: message`. For `@Validated` method parameters, the path includes the Java method and parameter names (e.g. `register.request.email`). This is low risk, but consider trimming it to the leaf node name once validated endpoints exist.
6. **Before deployment: backend port on all interfaces.** `docker-compose.yml:48` publishes `8080:8080` on 0.0.0.0. The spec requires this, and physical-device testing needs it. Stage 1 exposes only `/api/v1/health` and Swagger. Once stage 2 adds real endpoints on a dev machine, consider `127.0.0.1:8080:8080` as the default, with a documented override for LAN device testing.
7. **Before release: base URL and signing.** `app_config.dart:8-11` defaults to `http://10.0.2.2:8080` in every build mode. Release builds block cleartext, so this fails safe. Before release, require an `https://` `API_BASE_URL` for release builds. The release build still signs with debug keys (`android/app/build.gradle.kts:37`), which is template output and out of scope until release signing.
8. **Hardening (security.md: "Keep dependencies up to date / Scan for known vulnerabilities").** GitHub Actions are pinned by major tag (`@v7`, `@v6`, `@v2`), not by commit SHA, and the Docker base images are pinned by tag, not by digest. Consider SHA/digest pinning and a dependency scan (Dependabot or OWASP Dependency-Check) by stage 9. build.md also notes the Flutter SDK is behind current stable, and the newest riverpod and go_router can't resolve on it. That is a human decision, already flagged.

## Recommendation
Merge. No stage-1 security issues block it. Track notes 1 and 3 as explicit stage-2 acceptance items, and notes 2, 4, 6 and 7 as pre-deployment items.

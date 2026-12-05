# Job request: Voxa stage 1 — Scaffold + health check

Factory: /flutter-factory
Full project spec: docs/voxa-spec.md. This job covers ONLY build-order step 1. Do not implement auth, chat, or any later stage.

## Orchestrator decisions
- Java 21 is required, but the host has only JDK 17. Target Java 21; compile and run backend tests via the JDK 21 Docker image (e.g. `docker run --rm -v "$PWD/backend":/app -w /app maven:3.9-eclipse-temurin-21 mvn -B verify`). CI uses Java 21.
- Mobile state management: Riverpod (per the job and voxa-spec). Folder layout data / domain / presentation per voxa-spec; apply the Flutter skill's responsibilities (.claude/skills/flutter/SKILL.md, full text in flutterSkill.md) with Riverpod in place of Cubit.

## Scope
- Monorepo layout exactly as in the spec: /backend, /mobile, /docs, docker-compose.yml, README.md, .env.example, .github/workflows/ci.yml
- Backend: Java 21, Spring Boot 3.x, Maven. Include dependencies needed later (web, security, data-jpa, validation, flyway, postgresql, springdoc, webflux client) but keep security open for now with a permit-all SecurityFilterChain marked TODO for stage 2.
  - Profiles: dev and prod in application.yml; all secrets from env vars
  - Flyway V1 migration creating an empty baseline (no domain tables yet)
  - GET /api/v1/health → { "status": "UP", "version": "<app version>", "time": "<ISO-8601>" }
  - Global @RestControllerAdvice with the spec's error JSON shape { "code", "message", "timestamp" }
  - Swagger UI at /swagger-ui.html showing the health endpoint
  - Multi-stage Dockerfile
- docker-compose.yml: postgres 16 (with healthcheck + named volume) and backend (depends_on postgres healthy, uploads volume); `docker compose up` works with only a .env file copied from .env.example
- .env.example: DB vars, JWT secret placeholder, GEMINI_API_KEY placeholder, GEMINI_CHAT_MODEL, GEMINI_IMAGE_MODEL, IMAGE_GENERATION_ENABLED=false
- Mobile: Flutter latest stable, Dart 3, data / domain / presentation, Riverpod, go_router, dio
  - Base URL via --dart-define, default http://10.0.2.2:8080
  - Cleartext HTTP allowed in the debug manifest only
  - Material 3 light + dark theme set up in one theme file
  - A temporary Splash screen that calls /api/v1/health and shows "Backend connected · v<version>" or a clear error with a Retry button
- CI: backend build + tests; flutter analyze + flutter test
- README: overview, stage status table (stage 1 done, 2–9 pending), setup steps, env vars table, how to run backend and app

## Acceptance criteria
1. `docker compose up` starts Postgres + backend with no manual steps besides .env
2. GET /api/v1/health returns 200 with the JSON above; Swagger shows it
3. Flutter app on the Android emulator shows "Backend connected"; stopping the backend shows the error + Retry, and Retry works after restarting it
4. Tests: one backend test for the health endpoint (@WebMvcTest), one Flutter widget test for the Splash success and error states (mock the API)
5. `flutter analyze` has zero issues; CI passes
6. No API keys or secrets committed; .env is git-ignored
7. Store-compliance reviewer: only check the baseline for this stage (app id / bundle id com.omar.voxa or similar, app name, min/target SDK per current Play requirements, iOS deployment target set). Permissions, privacy and account rules are deferred to later stages; mark them as pending, not CHANGES.

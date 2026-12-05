# Voxa

Voxa is a voice assistant: you speak to an AI and get spoken, streamed text replies (and, optionally, generated images).
It is a monorepo with a Flutter app (`mobile/`) and a Spring Boot backend (`backend/`) backed by PostgreSQL.
The app never talks to the AI provider directly. The Gemini API key lives only on the server, which also handles auth, history and rate limits.

## Stage status

| Stage | Scope | Status |
|---|---|---|
| 1 | Scaffold both projects + docker compose + health endpoint, Flutter hits it | Done |
| 2 | Auth (register/login/refresh/logout) backend + Flutter screens + token storage | Pending |
| 3 | Conversations CRUD + Home screen | Pending |
| 4 | Non-streaming Gemini chat + Assistant screen with text input | Pending |
| 5 | Voice input (STT) + TTS replies | Pending |
| 6 | Streaming chat via SSE | Pending |
| 7 | Image generation (feature-flagged) + `/assist` intent routing + Gallery | Pending |
| 8 | Rate limiting + usage screen | Pending |
| 9 | Tests, CI, README, polish | Pending |

## Repository layout

```
backend/                Spring Boot 3.5 service (Java 21, Maven)
mobile/                 Flutter app (Android + iOS)
docs/openapi.yaml       OpenAPI spec exported from the running backend
docker-compose.yml      Postgres 16 + backend
.env.example            Environment template (copy to .env)
.github/workflows/ci.yml
```

## Prerequisites

- Docker with Docker Compose v2
- Flutter 3.50.2 (stable, Dart 3.14) and an Android emulator, to run the app
- Optional: JDK 21 to run the backend outside Docker. Not needed otherwise, because the build and tests run in the `maven:3.9-eclipse-temurin-21` image.

## Setup

```bash
cp .env.example .env              # the defaults work for local development
docker compose up -d --build      # starts postgres, then the backend once postgres is healthy
curl localhost:8080/api/v1/health
# {"status":"UP","version":"0.1.0","time":"2026-12-05T21:30:00.123Z"}
```

- Swagger UI: http://localhost:8080/swagger-ui.html
- OpenAPI JSON: http://localhost:8080/v3/api-docs
- Stop: `docker compose down`. To also delete the database and uploads volumes: `docker compose down -v`.
- If `.env` is missing, `docker compose` stops immediately and names the missing variables.
- If port 5432 is already in use on your machine (for example by a local Postgres), set `POSTGRES_HOST_PORT=5433` in `.env`. Postgres is published on `127.0.0.1` only.

## Running the app

With the backend running, start an Android emulator, then run:

```bash
cd mobile
flutter pub get
flutter run                                    # emulator: uses http://10.0.2.2:8080 (the host's localhost)
```

On a physical device, point the app at your machine's LAN address:

```bash
flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8080
```

Cleartext HTTP is allowed only in debug builds (`android/app/src/debug/AndroidManifest.xml`). Release builds need an HTTPS backend.

The stage-1 app shows a splash screen with `Backend connected · v<version>`. If the backend is unreachable, it shows an error with a **Retry** button.

## Running tests

Backend (no local JDK needed; the named volume caches Maven dependencies):

```bash
docker run --rm -v "$PWD/backend":/app -v voxa-m2:/root/.m2 -w /app maven:3.9-eclipse-temurin-21 mvn -B verify
```

On Windows Git Bash, use `MSYS_NO_PATHCONV=1` and `"$(pwd -W)/backend"` for the mount path.

Mobile:

```bash
cd mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

CI (`.github/workflows/ci.yml`) runs the same commands on every push and pull request.

## Environment variables

| Var | `.env.example` value | Used by | Notes |
|---|---|---|---|
| `POSTGRES_DB` | `voxa` | postgres, backend (`DB_NAME`) | |
| `POSTGRES_USER` | `voxa` | postgres, backend (`DB_USERNAME`) | |
| `POSTGRES_PASSWORD` | `change-me-local-only` | postgres, backend (`DB_PASSWORD`) | Placeholder; works locally as-is |
| `POSTGRES_HOST_PORT` | *(unset, default 5432)* | compose | Optional; host port for Postgres on 127.0.0.1 |
| `SPRING_PROFILES_ACTIVE` | `dev` | backend | Use `prod` for deployments |
| `JWT_SECRET` | `change-me-to-a-long-random-string` | backend | Not used until stage 2 |
| `GEMINI_API_KEY` | *(empty)* | backend | Never commit it; get one from Google AI Studio |
| `GEMINI_CHAT_MODEL` | `TODO-confirm-current-model-id` | backend | Confirm current IDs at https://ai.google.dev/gemini-api/docs/models (stage 4) |
| `GEMINI_IMAGE_MODEL` | `TODO-confirm-current-model-id` | backend | As above (stage 7) |
| `IMAGE_GENERATION_ENABLED` | `false` | backend | Needs billing; off on the free tier |

`docker-compose.yml` passes these to the backend as `DB_HOST=postgres`, `DB_PORT=5432`, `DB_NAME`, `DB_USERNAME`, `DB_PASSWORD` and `UPLOADS_DIR=/app/uploads`.
In the `prod` profile, every database variable is required and has no default.

The full README (architecture diagram, Gemini key guide, security decisions) arrives in stage 9.

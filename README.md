# Voxa

Voxa is a voice assistant: you speak to an AI and get spoken, streamed text replies (and, optionally, generated images).
It is a monorepo with a Flutter app (`mobile/`) and a Spring Boot backend (`backend/`) backed by PostgreSQL.
The app never talks to the AI provider directly. The Gemini API key lives only on the server, which also handles auth, history and rate limits.

Features: email sign-up and login; conversations with streamed replies (Server-Sent Events); voice input with live words and replies read aloud;
`/assist` routing that answers a message with text or a generated image; a Gallery of your images; daily limits shown on a Profile screen;
account deletion in the app; light and dark themes and text up to 200%.

## Architecture

```mermaid
flowchart LR
  subgraph Phone["Flutter app (Android, iOS)"]
    UI["Screens (Riverpod)"] --> Repo["Repositories + dio"]
    Repo --> Store["flutter_secure_storage
(tokens)"]
  end
  Repo -- "HTTPS JSON + SSE
Bearer JWT" --> API
  subgraph Server["Spring Boot backend (Docker)"]
    API["REST controllers
auth, limits, throttling"] --> Svc["Chat / image / assist services"]
  end
  Svc -- "x-goog-api-key
(server only)" --> Gemini["Google Gemini API"]
  API --> PG[("PostgreSQL 16
users, sessions, conversations,
messages, usage, login failures")]
  Svc --> Up[("uploads volume
generated images")]
```

The app only knows the backend URL. Every AI call, key, limit and stored file is on the server.

## Stage status

| Stage | Scope | Status |
|---|---|---|
| 1 | Scaffold both projects + docker compose + health endpoint, Flutter hits it | Done |
| 2 | Auth (register/login/refresh/logout) backend + Flutter screens + token storage | Done |
| 3 | Conversations CRUD + Home screen + design system (`mobile/DESIGN_SYSTEM.md`) | Done |
| 4 | Non-streaming Gemini chat + Assistant screen with text input | Done |
| 5 | Voice input (STT) + TTS replies | Done |
| 6 | Streaming chat via SSE | Done |
| 7 | Image generation (feature-flagged) + `/assist` intent routing + Gallery | Done |
| 8 | Daily limits, login throttling, stream cap, Profile usage screen, account deletion | Done |
| 9 | Tests, CI, README, polish | Done when job 009 merges |

## Screenshots

Android, against the local backend with the `dev,dev-fake-ai` profiles (sample replies and images, no Gemini key). The voice shots come from a development entry point that scripts the recognizer.

| Log in | Conversations | Speaking to Voxa |
|---|---|---|
| ![Log in](docs/screenshots/login-light.jpg) | ![Conversations](docs/screenshots/conversations-light.jpg) | ![Listening](docs/screenshots/voice-listening-light.jpg) |

| Reading a reply aloud (dark) | Gallery (dark) | Profile at 200% text |
|---|---|---|
| ![Reading aloud](docs/screenshots/read-aloud-dark.jpg) | ![Gallery](docs/screenshots/gallery-dark.jpg) | ![Profile, large text](docs/screenshots/profile-large-text.jpg) |

## Repository layout

```
backend/                Spring Boot 3.5 service (Java 21, Maven)
mobile/                 Flutter app (Android + iOS)
docs/openapi.yaml       OpenAPI spec of the backend (kept in sync by OpenApiSyncTest)
docs/screenshots/       README screenshots (at most 6 JPEGs, checked in CI)
docker-compose.yml      Postgres 16 + backend
.env.example            Environment template (copy to .env)
.github/workflows/ci.yml, .github/scripts/   CI and its grep gates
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

The app starts on a splash screen that checks the backend. If the backend is unreachable, it shows an error with a **Retry** button.
Otherwise it restores the stored session (`GET /api/v1/me`) and opens Home (your conversations; **Log out** is in the account menu), or Login / Register when there is no session.
Tokens are kept only in `flutter_secure_storage` (Keychain / Android Keystore).

### Voice (stage 5)

On the Assistant, the composer's round button is the **mic** while the text field is empty (it turns into **Send** once you type).
Tap it to talk: your words appear live above the text field, and tapping again (or pausing) sends them like a typed message.
The first time, Voxa explains why it needs the microphone before Android or iOS asks; if access is off for good, the message offers **Open settings**.
Replies to what you send are read aloud; the speaker button in the app bar turns that off (remembered on the device), and **Stop** silences the current reply.
Speech stops when you talk, leave the screen or switch apps. The text field always works, also when voice is unavailable.
Voxa never records or stores audio; transcripts are never logged and exist only as the message you send.

On the emulator, microphone input is off until you turn on **Enable Host Microphone Access** in Extended controls, and its recognizer may need the Google app.
To see every voice state without a microphone: `flutter run -t lib/dev/main_voice_demo.dart --dart-define=VOICE_DEMO_PERMISSION=ask` (see the file for the other options; development only).

## API summary

All endpoints are under `/api/v1` except `/account-deletion`. Swagger UI documents every request, response and error code; the
contract file is [`docs/openapi.yaml`](docs/openapi.yaml). Errors are JSON `{code, message, ...}`; 429 and 503 carry `Retry-After`.

| Area | Endpoints |
|---|---|
| Health | `GET /health` (public) |
| Auth | `POST /auth/register`, `/auth/login`, `/auth/refresh`, `/auth/logout` (public); `GET` and `DELETE /me`, `GET /me/usage` |
| Conversations | `GET`, `POST /conversations`; `PATCH`, `DELETE /conversations/{id}`; `GET /conversations/{id}/messages?before=&size=` |
| Chat | `POST /conversations/{id}/chat` and `/chat/stream` (SSE) `{content, clientMessageId}` |
| Assist | `POST /conversations/{id}/assist` and `/assist/stream`: the server decides text or image |
| Images | `POST /conversations/{id}/image` `{prompt, clientMessageId}`; `GET /images?before=&size=` (Gallery); `GET /images/{id}` (bytes, owner only) |
| Store page | `GET /account-deletion` (public HTML for the Play Console) |

Common errors: 400 `VALIDATION_ERROR`; 401 `UNAUTHORIZED` / `TOKEN_EXPIRED` / `TOKEN_INVALID`; 404 `CONVERSATION_NOT_FOUND` / `IMAGE_NOT_FOUND`
(also for another user's ids); 429 `DAILY_LIMIT_REACHED` / `TOO_MANY_STREAMS` / `IMAGE_IN_PROGRESS` / `RATE_LIMITED`; 502 `AI_PROVIDER_ERROR`;
503 `AI_PROVIDER_BUSY` / `IMAGE_GENERATION_DISABLED`.

## Auth

| Endpoint | Auth | Success | Errors |
|---|---|---|---|
| `POST /api/v1/auth/register` `{email, password, displayName}` | public | 201 `{accessToken, refreshToken, user}` | 400 `VALIDATION_ERROR`, 409 `EMAIL_TAKEN` |
| `POST /api/v1/auth/login` `{email, password}` | public | 200 same shape | 400, 401 `INVALID_CREDENTIALS` |
| `POST /api/v1/auth/refresh` `{refreshToken}` | public | 200 new pair | 400, 401 `TOKEN_EXPIRED` / `TOKEN_INVALID` |
| `POST /api/v1/auth/logout` `{refreshToken}` | public | 204 (idempotent) | 400 |
| `GET /api/v1/me` | `Authorization: Bearer <accessToken>` | 200 `{id, email, displayName, createdAt}` | 401 `UNAUTHORIZED` / `TOKEN_EXPIRED` / `TOKEN_INVALID` |
| `DELETE /api/v1/me` `{password}` | Bearer | 204: the account and all its data (conversations, messages, images and their files, usage, sessions) are gone | 400, 401, 403 `PASSWORD_INCORRECT`, 429 `RATE_LIMITED` |
| `GET /api/v1/me/usage` | Bearer | 200 `{imageGenerationEnabled, date, resetsAt, chat:{used,limit}, image:{used,limit}}` (UTC day) | 401 |
| `GET /account-deletion` | public | HTML page for the Play Console "delete account" URL: how to delete in the app, what is deleted, the support email | |

```bash
curl -s -X POST localhost:8080/api/v1/auth/register -H 'Content-Type: application/json'   -d '{"email":"omar@example.com","password":"s3cretpass","displayName":"Omar"}'
curl -s localhost:8080/api/v1/me -H "Authorization: Bearer <accessToken>"
```

Rules: email is trimmed and lower-cased (unique in any letter case); password 8+ characters, at most 72 UTF-8 bytes, with a letter and a digit; display name 2-50 characters.
In Swagger UI, use **Authorize** and paste the `accessToken` to call `/api/v1/me`.

Access tokens are HS256 JWTs valid for 15 minutes; refresh tokens are random, stored only as SHA-256 hashes, and valid for 30 days.
Every refresh revokes the presented refresh token and returns a new pair; presenting an already-used refresh token is treated as theft and revokes every session of that user.

The design choices behind these rules are under "Security decisions" below.

## Security decisions

- **The Gemini key is server-side only.** It is read from the backend environment, sent only in the `x-goog-api-key` header, and never
  appears in a URL, log line, error body or the app. CI fails when `mobile/` contains `GEMINI_API_KEY`, a Google key shape or the Gemini host.
- **Tokens.** Access tokens are HS256 JWTs valid for 15 minutes; refresh tokens are random, stored only as SHA-256 hashes, valid for 30 days.
  Every refresh revokes the presented token and returns a new pair. Presenting an already-used refresh token is treated as theft and
  revokes every session of that user. There is no grace window: a client that loses a refresh response and retries with the old token ends
  its sessions; the app's single-flight refresh keeps this rare. Rotating `JWT_SECRET` ends all access tokens (clients refresh); refresh
  tokens are not JWTs and survive it. The app keeps tokens only in `flutter_secure_storage`, excluded from Android backups.
- **Login never reveals whether an email exists.** Both failures return the same 401, and the unknown-email path still runs a BCrypt check.
  Throttling treats every email the same, with or without an account.
- **Login throttling** (state in Postgres, so it survives restarts; emails and client sources are stored only as HMAC-SHA-256 values under keys
  derived from `JWT_SECRET`). Each attempt is reserved atomically before the password is checked, so parallel guesses cannot pass a limit.
  - One *source* (an IPv4 address or an IPv6 /64) gets `AUTH_MAX_FAILURES` (5) wrong passwords for one email in 15 minutes; then that
    email is locked **for that source only** for 15 minutes (429 `RATE_LIMITED` with `Retry-After`, even with the right password).
  - One *network* (IPv4 /24, IPv6 /48) gets `AUTH_NETWORK_MAX_FAILURES` (10) for one email, so rotating addresses inside it does not help.
  - Per email, two ceilings lock the email for **new** sources: failures from `AUTH_EMAIL_MAX_NETWORKS` (4) distinct networks, or
    `AUTH_EMAIL_MAX_FAILURES` (20) failures in total.
  - The owner keeps access: a successful login remembers its source as *known-good* (at most 5 per account, forgotten after 30 days
    and when the account is deleted). A known-good source with no failures of its own in the window passes the per-network lock and both per-email
    ceilings; only its own source lock (5 failures from that source) still applies.
  - Residual risk: an attacker with addresses in several networks can block logins **from new sources** of one account for one
    window (15 minutes), for example a new phone or network. The owner's known-good sources keep working, and nothing reveals whether the email exists.
  - A second, in-memory limit counts login and register attempts per client address (`AUTH_IP_MAX_ATTEMPTS`, 20 per 15 minutes; IPv6 per /64
    and per /48). It never refuses an address it has no record for; when its table is full it drops the least used window.
- **Rate and cost limits.** Daily chat and image allowances per user, at most 2 AI text calls and 1 paid image at a time per user, and a global
  stream cap (see "Daily limits"). Old usage rows are deleted after `USAGE_RETENTION_DAYS`.
- **Account deletion** asks for the password and goes through the same login throttle. It deletes the account and all its data (conversations,
  messages, images and their files, usage, sessions, remembered login sources); tokens issued before are refused at once.
- **No content in logs.** Message text, titles, prompts, transcripts, emails and tokens are never logged, by the backend or the app (both
  have tests that capture the log output); Postgres runs with `log_error_verbosity=terse` so constraint errors do not print the row.
- **Other users' data answers 404**, exactly like data that does not exist, so ids are never confirmed.

## Daily limits (stage 8)

Every user gets `LIMIT_CHAT_PER_DAY` (30) chat replies and `LIMIT_IMAGE_PER_DAY` (5) images per UTC day; counts restart at 00:00 UTC. Over a limit the API answers 429 `DAILY_LIMIT_REACHED` with `Retry-After` (seconds to the reset), `resetsAt` and `kind` (`CHAT` or `IMAGE`) before any AI call. A call counts once the AI answered: a stored reply or image (also when a duplicate send with the same `clientMessageId` had stored the turn first), and a stream the client left after at least one `delta` reached it. AI errors, blocked or empty answers, our deadline before any `delta` (after one, the unit counts, as when the client leaves), a deleted conversation, a client that leaves before any `delta`, and replays of a completed `clientMessageId` cost nothing. A user may run `CHAT_MAX_STREAMS_PER_USER` (2) AI text calls at once, streamed or not (`/chat`, `/chat/stream`, `/assist`, `/assist/stream`; 429 `TOO_MANY_STREAMS`, `Retry-After: 3`), and one paid image at a time (429 `IMAGE_IN_PROGRESS`). `/assist` refuses with 429 before its intent classification when both limits are used up. The stream and image caps and the per-address login limit are in memory, per backend instance (Voxa runs on one node). The Profile screen shows today's counts and when they reset.

## Conversations

| Endpoint (`Authorization: Bearer <accessToken>`) | Success | Errors |
|---|---|---|
| `GET /api/v1/conversations?page=0&size=20` | 200 `{items:[{id,title,createdAt,updatedAt}], page, size, hasNext}`, newest activity first | 400 `VALIDATION_ERROR` (page < 0, size outside 1-50), 401 |
| `POST /api/v1/conversations` `{title?}` | 201 + `Location`, one item; a missing or blank title becomes "New chat" | 400, 401 |
| `PATCH /api/v1/conversations/{id}` `{title}` | 200 item, `updatedAt` moves it to the top | 400, 401, 404 `CONVERSATION_NOT_FOUND` |
| `DELETE /api/v1/conversations/{id}` | 204, permanent | 400 (malformed id), 401, 404 |

```bash
curl -s -X POST localhost:8080/api/v1/conversations -H "Authorization: Bearer <accessToken>"
curl -s "localhost:8080/api/v1/conversations?page=0&size=20" -H "Authorization: Bearer <accessToken>"
```

Rules: titles are trimmed, 1-100 characters (Unicode code points, so an emoji counts as one), with no control characters (line breaks, tabs).
Another user's conversation answers exactly like one that does not exist (404), so ids are never confirmed. Titles are user data and never appear in logs or error bodies.

## Known limitations

- The app streams replies (`POST /api/v1/conversations/{id}/chat/stream`, Server-Sent Events: `delta` `{text}`, then `done` (the same body as `POST /chat`) or `error` `{code, message, retryAfterSeconds?}`; `:keepalive` comments every 15 s). Errors before streaming are normal JSON responses (400, 401, 404, 503). A reverse proxy in front must not buffer or compress `text/event-stream` (the backend sends `X-Accel-Buffering: no` and has response compression off).
- A streamed reply that breaks mid-way is not stored: the partial text stays on screen marked "not saved" with Retry, until you leave the Assistant. Retry sends the same `clientMessageId`, so a turn that did complete is returned, not asked again.
- A message that failed to send stays on screen with Retry only while the Assistant is open; it is never stored (the server writes nothing when the AI fails), so it is gone after leaving the screen.
- The first message of a "New chat" sets its title (first 100 characters); a renamed conversation keeps its title.
- Page numbers shift when conversations are created or deleted elsewhere while you scroll; the app removes duplicate rows, but a row can be skipped until the next pull-to-refresh.

## Running tests

Backend (no local JDK needed; the named volume caches Maven dependencies). The `*IntegrationTest` classes start
`postgres:16-alpine` with Testcontainers, so Docker must be running and the container needs the Docker socket:

```bash
docker run --rm -v "$PWD/backend":/app -v voxa-m2:/root/.m2   -v /var/run/docker.sock:/var/run/docker.sock -e TESTCONTAINERS_HOST_OVERRIDE=host.docker.internal   -w /app maven:3.9-eclipse-temurin-21 ./mvnw -B test
```

On Windows Git Bash, use `MSYS_NO_PATHCONV=1`, `"$(pwd -W)/backend"` for the mount path and `//var/run/docker.sock` for the socket.
With a local JDK 21, `cd backend && ./mvnw test` works directly. Without Docker the integration tests fail (they are never skipped silently).

Mobile:

```bash
cd mobile
dart format --output=none --set-exit-if-changed lib test
flutter analyze
flutter test
```

CI (`.github/workflows/ci.yml`) runs the same commands on every push and pull request (`flutter analyze --fatal-infos`). The backend job runs `./mvnw -B verify` directly on the runner (JDK 21 via `actions/setup-java`), where Testcontainers uses the runner's Docker.
Before the Flutter setup, the mobile job runs two grep checks from `.github/scripts/`: no Gemini key or host under `mobile/`, and every
`docs/screenshots/*` file the README shows exists (at most 6 JPEGs, each under 250 KB).

OpenAPI: `OpenApiSyncTest` fails when `docs/openapi.yaml` differs from what the backend serves (it also checks that every route and
error code is documented). After an API change, regenerate the file and commit it:

```bash
cd backend && ./mvnw test -Dtest=OpenApiSyncTest -Dvoxa.openapi.write=true
```

In Docker, mount the repository root (not only `backend/`) so the test can reach `docs/`: `-v "$PWD":/repo -w /repo/backend`.
With only `backend/` mounted the test is skipped with a reason; in CI (`CI` set) it never skips.

## Environment variables

| Var | `.env.example` value | Used by | Notes |
|---|---|---|---|
| `POSTGRES_DB` | `voxa` | postgres, backend (`DB_NAME`) | |
| `POSTGRES_USER` | `voxa` | postgres, backend (`DB_USERNAME`) | |
| `POSTGRES_PASSWORD` | `change-me-local-only` | postgres, backend (`DB_PASSWORD`) | Placeholder; works locally as-is |
| `POSTGRES_HOST_PORT` | *(unset, default 5432)* | compose | Optional; host port for Postgres on 127.0.0.1 |
| `SPRING_PROFILES_ACTIVE` | `dev` | backend | Use `prod` for deployments |
| `JWT_SECRET` | `change-me-to-a-long-random-string` | backend | HS256 signing key, at least 32 bytes; generate with `openssl rand -base64 48`. The placeholder is accepted only in the `dev` profile (with a warning); `prod` refuses to start with it |
| `JWT_ACCESS_TOKEN_TTL` | *(unset, default `PT15M`)* | backend | Optional ISO-8601 duration |
| `JWT_REFRESH_TOKEN_TTL` | *(unset, default `P30D`)* | backend | Optional ISO-8601 duration |
| `GEMINI_API_KEY` | *(empty)* | backend | Never commit it; see "Getting a Gemini key". Empty: chat answers 502 `AI_PROVIDER_ERROR`, the app still starts |
| `GEMINI_CHAT_MODEL` | `gemini-3.8-flash` | backend | A specific stable model id from https://ai.google.dev/gemini-api/docs/models (checked 2026-12-07); never a `*-latest` alias |
| `GEMINI_BASE_URL` | *(unset, default `https://generativelanguage.googleapis.com`)* | backend | Optional; tests point it at a local mock server |
| `GEMINI_CHAT_TIMEOUT` | *(unset, default `PT30S`)* | backend | Optional read timeout of one Gemini call; for a streamed reply, the longest gap between two chunks |
| `CHAT_STREAM_DEADLINE` | *(unset, default `PT120S`)* | backend | Optional cap on one streamed reply; then `error` `AI_PROVIDER_ERROR` and the AI call is cancelled |
| `CHAT_STREAM_MAX_CONCURRENT` | *(unset, default `32`)* | backend | Optional; streams beyond it get 503 `AI_PROVIDER_BUSY` (no queue) |
| `GEMINI_IMAGE_MODEL` | `gemini-3.1-flash-lite-image` | backend | Stage 7 images (Stable, about $0.034 per 1K image; fallback `gemini-3.1-flash-image`). Blank or `TODO…`: `/image` answers 502 |
| `GEMINI_INTENT_MODEL` | `gemini-3.1-flash-lite` | backend | `/assist` classifier (text or image); empty uses `GEMINI_CHAT_MODEL` |
| `GEMINI_API_VERSION` | *(unset, default `v1beta`)* | backend | Optional; `v1` is also documented for `generateContent` |
| `GEMINI_IMAGE_TIMEOUT` | *(unset, default `PT60S`)* | backend | Optional read timeout of one image call |
| `GEMINI_INTENT_TIMEOUT` | *(unset, default `PT10S`)* | backend | Optional read timeout of the `/assist` classification; on timeout the message is answered as text |
| `CHAT_STREAM_IMAGE_DEADLINE` | *(unset, default `PT180S`)* | backend | Optional cap on a streamed image turn (classify + image call + one retry); the image is still stored if it passes |
| `IMAGE_GENERATION_ENABLED` | `false` | backend | Needs billing (no free tier for image models). Each user can create at most `LIMIT_IMAGE_PER_DAY` images a day, so the cost per user is capped |
| `LIMIT_CHAT_PER_DAY` | *(unset, default `30`)* | backend | Chat replies per user per UTC day |
| `LIMIT_IMAGE_PER_DAY` | *(unset, default `5`)* | backend | Images per user per UTC day |
| `LIMIT_IMAGES_IN_FLIGHT_PER_USER` | *(unset, default `1`)* | backend | Paid image calls one user may run at once (429 `IMAGE_IN_PROGRESS`) |
| `CHAT_MAX_STREAMS_PER_USER` | *(unset, default `2`)* | backend | AI text calls (streamed or not) one user may run at once (429 `TOO_MANY_STREAMS`) |
| `AUTH_MAX_FAILURES` / `AUTH_FAILURE_WINDOW` / `AUTH_LOCK_DURATION` | *(unset: `5`, `PT15M`, `PT15M`)* | backend | Wrong passwords for one email from one source (IPv4 address, IPv6 /64) before that pair is locked; the window and the lock length |
| `AUTH_NETWORK_MAX_FAILURES` | *(unset, default `10`)* | backend | The same from one network (IPv4 /24, IPv6 /48); at least `AUTH_MAX_FAILURES` |
| `AUTH_EMAIL_MAX_FAILURES` | *(unset, default `20`)* | backend | Failures of one email in total before it locks for new sources (known-good sources still log in); at least `AUTH_MAX_FAILURES` |
| `AUTH_EMAIL_MAX_NETWORKS` | *(unset, default `4`)* | backend | Distinct failing networks of one email before it locks for new sources; at least 2 |
| `AUTH_IP_MAX_ATTEMPTS` / `AUTH_IP48_MAX_ATTEMPTS` / `AUTH_IP_WINDOW` | *(unset: `20`, `100`, `PT15M`)* | backend | Login and register attempts per client address (IPv6: per /64 and per /48) |
| `AUTH_TRUSTED_PROXY_HEADER` | *(empty)* | backend | Only behind a reverse proxy that sets it (e.g. `X-Real-IP`); empty = the socket peer. Never set it when clients can reach the backend directly |
| `VOXA_SUPPORT_EMAIL` | *(empty)* | backend | Shown on `GET /account-deletion`. Required in the `prod` profile (startup fails when blank) |
| `MAX_IMAGE_BYTES` | *(unset, default `8MB`)* | backend | Optional cap on one decoded image from the provider |
| `USAGE_RETENTION_DAYS` | *(unset, default `30`)* | backend | Days a daily usage row is kept after its day; a daily job deletes older rows |
| `SERVER_PORT` | *(unset, default `8080`)* | backend | Optional HTTP port |
| `DB_HOST` / `DB_PORT` / `UPLOADS_DIR` | *(set by compose)* | backend | Outside compose: defaults `localhost`, `5432`, `./uploads` in `dev`; required in `prod` (except `UPLOADS_DIR`) |

Required: `POSTGRES_DB`, `POSTGRES_USER`, `POSTGRES_PASSWORD`, `JWT_SECRET`, and in `prod` also `VOXA_SUPPORT_EMAIL`; chat needs
`GEMINI_API_KEY`. Every variable marked *(unset ...)* is optional and shows its default.

`docker-compose.yml` passes these to the backend as `DB_HOST=postgres`, `DB_PORT=5432`, `DB_NAME`, `DB_USERNAME`, `DB_PASSWORD` and `UPLOADS_DIR=/app/uploads`.
In the `prod` profile, every database variable is required and has no default.
The backend refuses to start when `JWT_SECRET` or a database variable is missing, and the error names the variable.

### Getting a Gemini key

1. Sign in at https://aistudio.google.com and create an API key (Get API key).
2. Put it in `.env` as `GEMINI_API_KEY=...` (never commit `.env`), keep `GEMINI_CHAT_MODEL` at a current stable id, and restart the backend.
3. The key is sent only in the `x-goog-api-key` header, never in a URL, log line or error body. The mobile app never sees it.
4. Images (stage 7) need billing on the Google Cloud project of the key: image models have no free tier. Turn on billing, then set `IMAGE_GENERATION_ENABLED=true`. The daily limit (`LIMIT_IMAGE_PER_DAY`, 5 images per user) caps the cost per user; still watch the bill, since every new account gets its own allowance. Without billing the app hides image actions and the Gallery says image generation is coming soon. For screenshots without a key, run the backend with the `dev,dev-fake-ai` profiles: it returns bundled sample images.

## Pending before release

- Privacy: conversation titles and message content are stored on our server, and messages are sent to Google Gemini for processing (data shared with a third party). Cover this in the privacy policy, the Play Data Safety form and the App Store App Privacy labels.
- AI-generated content (Google Play AI-content policy, Apple 1.2): add an in-app way to report or flag an assistant reply **and a generated image**, and a consent / notice that messages and image prompts are processed by an AI provider (Google Gemini), before release. Not built yet. Image moderation relies on Gemini's safety filters; blocked results are shown as "couldn't create" errors. Declare generative AI text and image output in the content rating.
- Generated images are stored on our server (`uploads` volume) for as long as their conversation. Deleting a conversation deletes its images; account deletion deletes the image files too (after the database commit, best effort; a file that cannot be removed is logged without its path). Declare user-generated images in the Play Data Safety form. A sweep for orphaned files is not built.

- Voice (stage 5), owner decisions before release:
  - Speech recognition is done by the platform, not by Voxa. On Android the app asks for the on-device recognizer (Android 12+, when the device has one for the language) and otherwise uses the default recognizer, which Android documents as "likely to stream audio to remote servers" (Google on most devices). On iOS the app uses Apple's standard recognizer (`SFSpeechRecognizer`), which may send audio to Apple; on-device-only is not requested because the plugin cannot check support before listening. The iOS permission text says so.
  - The resulting text is sent to the Voxa backend as a normal message (already declared as user content).
  - Replies are spoken by the system text-to-speech engine. No source found says where engines synthesize, so make no on-device claim.
  - Play Data safety: Google's form does not say whether audio streamed by an OS speech service counts as "collected" by the app ("Voice or sound recordings"). Decide and declare it, and cover it in the privacy policy and App Store privacy labels.
  - iOS voice is configured (usage strings, permissions) but not built or tested: there is no macOS host. flutter_tts is CocoaPods-only (no Swift package), so the iOS build falls back to CocoaPods for it.
- Account deletion is in the app (Profile, Delete account). For the Play Console "delete account" URL use `https://<backend host>/account-deletion` and set `VOXA_SUPPORT_EMAIL`.
- Privacy policy and the Play Data Safety / App Store App Privacy declarations (email and display name are collected).
- Cleanup job for expired and revoked refresh tokens (and the race between a refresh and "revoke all sessions"): a database design item.
- Limits are per account: someone who creates many accounts gets many allowances. Sign-up has only the per-address limit (no email confirmation or CAPTCHA); revisit before a public launch.
- App Review demo account (a working login for Apple and Google reviewers, provided in the store submission notes).
- Release signing with an upload key (Play App Signing); release builds are currently signed with the debug key from the Flutter template.
- HTTPS for release builds; require `SPRING_PROFILES_ACTIVE=prod` explicitly (the default `dev` profile accepts the placeholder secret).
- Managed Postgres: set `log_error_verbosity = terse` in the server parameters, as `docker-compose.yml` does. The default verbosity writes the DETAIL line of constraint errors (for example the email of a duplicate account) to the database log.
- iOS (no macOS host so far): the deployment target (15.0), `ios/Podfile` (platform 15.0, `permission_handler` limited to the microphone and
  speech recognition) and `ios/Runner/PrivacyInfo.xcprivacy` are a skeleton written in stage 9. On a Mac: `pod install`, build, run on a
  device, and check the Xcode privacy report against the plugins' own manifests and the App Privacy answers.
- Android release: check the merged **release** manifest (backup is off and the secure-storage files are excluded since stage 9; only
  `INTERNET` and `RECORD_AUDIO` are requested) and the target API level required by Google Play at submission time.
- In-app consent before the first message is sent to Google Gemini, and "Report this reply / image" (needs a backend report endpoint and a
  decision on where reports go).
- Conversations are offset-paged (rows can be skipped while others change); keyset paging needs an API change.

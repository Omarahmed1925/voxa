VERDICT: PASS

Scope: full diff df780eb..HEAD (release review, opus). Checked end to end: Gemini key, JWT/refresh, authz/IDOR,
V10 consent gate, reports, account deletion, validation, CORS/prod profile, compose/.env.example, log hygiene,
Android/iOS storage, backup and network config. No blocking issues. Two LOW items, both owner-side hardening
that can go in a follow-up or be folded into docs before tagging.

### Findings

**LOW: docs/release.md:13-18 does not tell the owner to keep the backend port off the public interface**
- `docker-compose.yml` publishes `"8080:8080"` on all interfaces. release.md says to "put the HTTPS proxy in
  front of port 8080" but, unlike the Postgres bullet, never says to bind it to `127.0.0.1` or drop `ports:`.
- Risk: (a) clients can reach plain HTTP directly and send bearer and refresh tokens in cleartext; (b) with
  `AUTH_TRUSTED_PROXY_HEADER` set (as the same section suggests), a direct client sets `X-Real-IP` itself and
  gets around the per-source/per-network login throttle and the per-IP limiter. `ClientIpResolver` javadoc and
  application.yml already warn about this; the owner runbook does not. The per-email ceilings still hold, so
  this is not a new defect in the frozen lockout design.
- Fix: in release.md §1, add "bind the backend to `127.0.0.1:8080:8080` (or leave it unpublished on the proxy's
  network); set `AUTH_TRUSTED_PROXY_HEADER` only when the app can be reached through the proxy alone."

**LOW: mobile/lib/core/config/app_config.dart:11-14 lets a release build fall back to `http://10.0.2.2:8080`**
- If `--dart-define=API_BASE_URL` is forgotten, the result is fail-closed (cleartext is blocked on Android
  release and there is no iOS ATS exception), so no data is exposed. It is a store-review/brick risk, not a leak.
- Fix (optional): assert `kReleaseMode` implies an `https://` base URL, or have `tool/check_manifest.dart`/CI
  check the dart-define for appbundle/ipa builds.

### Verified (no action)
- Key: `git log -p --all` has no real `AIza[...]{30,}`. The `-S AIza` hits are patterns, docs and the fake
  `AIzaSyD-abcdef…` in no_ai_provider_test. `mobile/` reads only `API_BASE_URL`/`PRIVACY_POLICY_URL`. No `.env`,
  `key.properties` or `*.jks` is tracked, and all are gitignored.
- JWT: HS256 is pinned, `type=access` is required, the user must exist on every request (ActiveUserCheck).
  Refresh tokens are SHA-256 hashed, rotation is atomic (`revokeIfActive`), and reuse revokes every session.
- Consent: AiConsentInterceptor on `/api/**` gates all 5 AI routes (chat, chat/stream, image, assist,
  assist/stream). It runs before binding and ownership checks, and fails closed when there is no principal. The
  ASYNC skip covers only the re-dispatch of an already gated stream. There are no other AiProvider callers, and
  the test pins the annotated set.
- Reports: ownership is in SQL (`c.user_id`, assistant role only; `images.user_id`), and a foreign id gets the
  same 404. The note is ≤500 code points with no control characters. Repeats are idempotent through
  `ux_content_reports_user_message`. 20/h with the user row locked, so the cap is exact. Logs carry ids and the
  reason only, and `ReportRequest.toString` masks the note. User FK cascade covers deletion.
- IDOR: conversations, messages and images are all scoped by `findByIdAndUserId` / a `userId` predicate.
- Legal pages: the support email is HTML-escaped, with CSP `default-src 'none'`, nosniff, and no user input.
- Prod: Swagger off, no CORS, dev-fake-ai excluded, the placeholder JWT and an empty support email refuse
  startup. Error bodies carry no stack trace or message.
- Mobile: allowBackup=false, backup/extraction rules exclude secure-storage prefs, cleartext only in the debug
  NSC (10.0.2.2/localhost), Keychain `first_unlock_this_device`. The dio logger runs in debug only with no
  headers or bodies. The image fetcher sends the token only to the anchored `^/api/v1/images/<uuid>$` path.
  The consent router follows only in-app paths.

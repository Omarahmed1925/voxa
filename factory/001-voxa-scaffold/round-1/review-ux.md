VERDICT: PASS

## Findings (stage 1 only; the splash is temporary)

### Acceptance criteria (UX-visible)
- AC3a: PASS. `splash_screen.dart:93` renders `Backend connected · v${health.version}` (U+00B7). Screenshot `evidence/1-connected.jpg` shows "Backend connected · v0.1.0".
- AC3b: PASS. `evidence/2-error-backend-stopped.jpg` shows a title, a plain-language message and a Retry button. No raw exception text appears. `splash_screen.dart:50-52` falls back to a generic string for non-AppException errors.
- AC3c: PASS. `evidence/5-retry-loading.jpg` shows the spinner with "Connecting…" and "Voxa" still visible. `skipLoadingOnRefresh/Reload: false` (`splash_screen.dart:31-32`) makes the spinner appear on Retry.

### What works well
- Messages are distinct and actionable (`error_interceptor.dart:7-14`). "Check that the backend is running" covers connection refused. "The server took too long to respond. Please try again." covers timeouts (`evidence/4-...jpg`). Backend `message` is passed through for bad responses.
- The brand name stays visible in all three states, so the layout does not jump around.
- Icons come with text, so state is not conveyed by color alone.
- Colors and text styles come from the theme. Light and dark themes are supported.
- Layout is robust: the content is in a `SingleChildScrollView` inside a `SafeArea`, so large text scaling will scroll rather than overflow.
- `FilledButton` has the Material default 40dp minimum height and a 64dp minimum width. The screenshot shows a roughly 90x45dp button at about 2.6x density, which is fine. This is the one tappable control.
- Contrast is good: dark text on a light surface, and white on the seed-colored button. The error text uses `onSurfaceVariant`, which is acceptable.

### README (developer experience)
- A new dev can get running from the README alone. The sequence is `cp .env.example .env`, then `docker compose up -d --build`, then curl, and there are Swagger links.
- The `POSTGRES_HOST_PORT` note (README.md:51) is clear. It says when to use it and that Postgres is bound to 127.0.0.1. It matches `.env.example:13` (commented out) and `docker-compose.yml:16` (`${POSTGRES_HOST_PORT:-5432}`). Env table row at README.md:101 is consistent.
- The env var table matches spec §4.4 plus the extra optional var.
- The emulator vs. physical-device `API_BASE_URL` instructions are clear, and the cleartext-in-debug-only note is useful.

### Minor suggestions (non-blocking, none needed for this round)
- 🟡 Accessibility: no explicit `Semantics`. The success and error blocks are plain `Text` and `Icon` widgets, so TalkBack reads them in order, and the icons are decorative. For later stages, consider `Semantics(liveRegion: true)` on the status text and a `semanticLabel` on the progress indicator ("Connecting…"), so screen readers announce state changes after Retry. The `CircularProgressIndicator` has no semantics label (`splash_screen.dart:71`).
- 🟡 The error title "Can't reach the backend" and the body "Can't reach the server…" (`splash_screen.dart:117`, `error_interceptor.dart:7`) are near-duplicates. This is visible in `evidence/2-...jpg`. For a ServerException with a backend message, the title "Can't reach the backend" may be slightly inaccurate, because the server was reached. This is stage-1 temporary, so just a note.
- 🟡 README: the Windows note (README.md:81) is terse. The mobile test commands assume the reader is already in a Flutter-ready shell. Fine for a dev audience.
- Later-stage notes only: the Retry button is not disabled during loading, but it is not rendered then either, so double taps are impossible. Localization and hardcoded English strings can wait for the real screens.

## Recommendation
Approve the UX for stage 1. The flow is clear, and the error and loading feedback are verified on the emulator with screenshots. The README is sufficient to get started. The accessibility semantics suggestions can be picked up when the real screens replace this splash.

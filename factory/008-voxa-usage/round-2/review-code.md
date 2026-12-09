VERDICT: PASS

Reviewed `git diff 30b306f..HEAD` (backend main + mobile lib in full, tests skimmed). No real defects. I did not rerun the suites. build.md round 2 shows backend 406/0 failures and mobile format/analyze/682 passing, and nothing in the diff made that output doubtful.

### Quota paths checked (all correct)
- **Stream, client leaves:** the CAS `STREAMING -> LEFT_BY_CLIENT` (`ChatStreamService.java:555`) is the only way to that state. `cleanUp()` (line 276) keeps the unit only when `deltas > 0`, otherwise `settle` refunds it. `deltas` is incremented only after a successful `emitter.send`, so a failed first send refunds. `/assist/stream` IMAGE turns never send a `Delta`, so they cannot be kept by this path.
- **Deadline, SSE timeout, provider error, deleted conversation:** these still go through `CANCELLED` or `fail()` and refund.
- **Duplicate `clientMessageId` loser:** `ChatService.answer`, the stream store path and `ImageTurnService.store` all keep the unit once the provider answered and `store` returned. The loser's image file is still removed.
- **Reply cap:** every acquire has a release.
  - `ChatService.chat` and `AssistService.assist` release in `finally`.
  - The stream path releases on a `preflight.check()` throw (line 154), on `RejectedExecutionException` (`cleanUp()` at line 326), and in the wrapper's `finally`, which runs even if the task was cancelled before it started.
  - The acquire sits after the replay check in all four paths, so a replay never takes a slot.
- **`/assist` ordering:** replay, then slot, then `requireAnyLeft`, then `classify()`. The stream variant puts `requireAnyLeft` inside the preflight, after the slot, with the release on throw. No paid call happens at 0/0.
- **HKDF and HMAC:** `hkdf32` equals RFC 5869 extract plus expand T(1) (info || 0x01). Salt and info are non-empty, so `SecretKeySpec` cannot throw. The key is derived once in the constructor. `hash` is now an instance method, so every caller uses the keyed form.
- **`IpRateLimiter`:**
  - `purge` runs at most once per `PURGE_INTERVAL`, and `nextPurge` advances only when a pass actually runs.
  - The victim scan takes the first expired, non-`keep` window and breaks, so it never evicts a live window while an expired one exists. The `oldest` fallback is unchanged.
  - A clock stepping backwards only delays the purge. The expired-first scan still holds.

### Minor, not blocking
- 🟢 `mobile/lib/presentation/auth/attempt_wait.dart` (`waitIfThrottled` / `waitAwareMessage`): `_waitEnded` is cleared only when a new throttle arrives with `retryAfterSeconds > 0`. A later `RATE_LIMITED` with no `Retry-After` would show no banner after an earlier wait ended. The backend always sends `Retry-After` on these routes, so this cannot happen today. Cheap hardening: reset `_waitEnded = false` before the early return.
- 🟢 `ChatStreamService.Session.deltas` is a plain `int`. `cleanUp` runs on the stream thread or on the rejection path (where `deltas` is 0), so there is no race today. The field comment (line 253) says this, which is good. Keep it that way if `cleanUp` ever moves threads.
- 🟢 The `TooManyStreamsException` / `TOO_MANY_STREAMS` name now covers non-streamed calls. This is documented in build.md, and the code is kept for client compatibility.

### Mobile
Assistant limit state, Profile danger zone, `AppButton.destructiveOutlined` and the login/register/delete countdown via `attempt_wait` are consistent.
- The timer is cancelled in `dispose` and guarded by `mounted`.
- `setState` runs only when the displayed text changes, once a minute.
- The `Material` import path is `material_ui`, and there are no raw `Duration(milliseconds:)` or `Curves.` literals and no `showSnackBar` in the changed lines.

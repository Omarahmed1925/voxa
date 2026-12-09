## Implementation Summary (008-voxa-usage, round 2)

Branch `factory/008-voxa-usage`, not pushed. Round 1: 940174b … a96b46f (Profile/usage, limits, login throttle, account deletion; see git history). Round 2: cb390b6 security · 6f112e4 page, log retention and IP purge · 2823b70 expired-window eviction · 571889a Assistant · 6510d21 Profile · 1a54fdb Login · 66eb98e README.

### Round 2: review fixes (round-1/review-security.md CHANGES; UI, UX and visual iter-1 notes)
1. **Streams:** a new `LEFT_BY_CLIENT` state is set by the same CAS as cancel. When the client leaves after ≥ 1 delta, the unit is **kept**. When it leaves before any delta, the unit is refunded. Our deadline, provider errors and a deleted conversation still refund.
2. **Paid calls:** the unit is kept whenever the provider answered, including the loser of a duplicate `clientMessageId` race (chat and image). One per-user cap now covers **all AI text calls** (`/chat`, `/chat/stream`, `/assist`, `/assist/stream`). It is `InFlightLimits.acquireReply`, default 2, and keeps the code `TOO_MANY_STREAMS` (documented).
3. **Non-streamed /assist:** the reply slot is taken first, then `requireAnyLeft` (both kinds used up → 429 `DAILY_LIMIT_REACHED`, kind CHAT) runs **before** `classify()`.
4. **Lockout key:** HMAC-SHA-256 of the normalised email. The key comes from HKDF-SHA-256 over `JWT_SECRET` (salt `voxa/login-failures`, info `email-key/v1`). The column is unchanged, so there is no migration.
5–9. **UI:**
   - Profile: Today/Account/Danger zone titles; Delete account is now outlined destructive (`AppButton.destructiveOutlined`) in a Danger zone below Log out.
   - Assistant: the limit message appears once (the banner carries the time, the turn a short note); a Retry appears only at the reset; "in about 7 hours".
   - Login: 24dp under the banner; the email field wraps; the wait counts down and its banner clears.
   - Dialog: 8dp gap above the field. The scrim is the shared AppDialog token, unchanged (evidence/README).
10. **/account-deletion page:** email requests are done "within 30 days"; logs are a fixed 50 MB that is overwritten. Compose now rotates the backend log with `json-file` 10m×5; before this, Docker kept the logs without limit.
11. **IpRateLimiter:** a purge at most once per second plus the 10-min cleanup. The victim scan drops an expired window before any live one. New addresses are still never refused.

### Tests (real counts, full suites run once at the end)
- **Backend** `./mvnw -B test` (JDK 21 image, Testcontainers postgres:16): **406 tests, 0 failures** (398 in round 1). New since round 1:
  - real HTTP: one delta then disconnect → usage +1; disconnect before any delta → 0; 10 parallel `/chat` with one clientMessageId → 2×201 and 8×429, 2 provider calls, usage 2
  - `/assist` at 0/0 → 429 with no classify call (AssistServiceTest and integration)
  - the keyed hash is not SHA-256(email); HKDF matches RFC 5869 TC1
  - deletion page text; purge only removes expired windows; expired-before-live eviction (mutation-checked)
- **Mobile** `dart format --set-exit-if-changed . && flutter analyze && flutter test`: 0 changed, no issues, **682 passed** (678 in round 1). New:
  - countdown 3 min → 2 min → banner gone, Log in enabled
  - email wraps at 320dp and 200%
  - Assistant: the banner and note say it once, Discard only before the reset
  - Profile: section titles, outlined Delete account below Log out
  - AppButton outlined variant
```
[INFO] Tests run: 1, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 4.625 s -- in com.omar.voxa.user.ActiveUserCacheRaceIntegrationTest
[INFO] Tests run: 9, Failures: 0, Errors: 0, Skipped: 0, Time elapsed: 2.017 s -- in com.omar.voxa.user.MeControllerTest
[INFO] Tests run: 406, Failures: 0, Errors: 0, Skipped: 0
[INFO] BUILD SUCCESS
[INFO] Total time:  05:00 min
00:37 +682: All tests passed!   (flutter test; analyze: No issues found!; format: 0 changed)
```

### Deviations from the spec (updated)
- **AC5 replaced:** "a disconnect counts 0" now applies only before the first delta. After a delta the unit is kept, and a stored or duplicate-loser answer is always kept.
- `TOO_MANY_STREAMS` now also refuses non-streamed `/chat` and `/assist` past the shared cap. The code name is kept for clients.
- Round-1 deviations still stand: per-email lock in Postgres (AC16); free `/assist` classification; `IMAGE_IN_PROGRESS`; `kind` field; 30 s active-user cache; Profile icon on Home; no autofocus in the dialog.

### Owner flags
- Log retention is size-based (50 MB rotating), not time-based. Postgres backups are not covered by the page; if backups exist, add their retention.
- The dark-theme filled destructive is pale per M3 (#FFB4AB, contrast about 7.6:1). Choose whether to keep it.
- DESIGN_SYSTEM proposals (not edited): `destructiveOutlined` button; a Profile section title (titleMedium); a Danger zone pattern; the usage bar, limit note and banner, and the "Images are off" row from round 1.

### Visual evidence: [evidence/README.md](evidence/README.md) (8 v2 shots, device countdown check)
**Review shots:** v2-profile-normal-light.jpg, v2-profile-imagesoff-dark.jpg, v2-profile-nearlimit-text200.jpg, v2-assistant-limit-light.jpg, v2-delete-dialog-dark-text200.jpg, v2-login-locked-text200.jpg

### Acceptance Criteria Status
- ✓ 1–4, 6–8 · ✓ 5 as replaced above · ✓ 9–13 (AC13 real stack in round 1, evidence/ac13-real-stack.txt) · ✓ 14–19 · ✓ 20–26

DECISION: APPROVE

## Summary
Job 009 (tests, CI, README, polish, login-lockout hardening) meets the spec. Branch factory/009-voxa-polish is 0 behind main and 18 ahead (`git rev-list --left-right --count main...HEAD` = 0 18).

## Checks
- Round-2 reviews: code, security and store-compliance PASS. Database, performance, ux and ui are carried over from round 1. Each carry-over cites diff evidence that the round-2 diff (4e2e00a..f7d8d4b) touches no SQL, query, presentation or theme file.
- Round-1 store-compliance CHANGES (iOS AppFrameworkInfo MinimumOSVersion 13.0) is fixed. The value is now 15.0, and `release_config_test.dart` pins it.
- Round-1 code and security findings are fixed: the LoginThrottle reservation leak, the ChatStreamWorkersTest timing, the non-literal proxy header (ClientIpResolver IP-literal check), the secrets-gate scope (path-exact skip), and the README wording.
- Tests: the orchestrator's fresh full run on the round-2 head passed. Backend `./mvnw -B verify`: 433 run, 0 failures, 0 errors, 0 skipped, BUILD SUCCESS, with OpenApiSyncTest run. Mobile: dart format clean, `flutter analyze --fatal-infos` no issues, `flutter test` 708 passed.
- build.md has no "Round 2" section because the builder was paused. I used the orchestrator's results above and the round-2 reviewers' reading of the diff.
- Visual loop: round-1 reviewer-ui served as iteration 1 and scored 90/100 against the 85 threshold. It opened 6 real screenshots in light, dark and large-text modes. Round 2 changed no presentation files, so no further iteration was needed.
- Store-compliance does not block, and nothing is escalated. No reviewer reports a blocking issue.

## Carry-forward to release job 010 (all non-blocking)
Store compliance (the release job must re-run the full checklist: Data Safety, App Privacy, privacy policy URL):
- Add `ITSAppUsesNonExemptEncryption` to Info.plist (export compliance).
- The consent screen must name Google Gemini as the third party that receives user content (Apple 5.1.1(v), 5.1.2(i)).
- The release manifest check must cover `NSAppTransportSecurity` and Android `usesCleartextTraffic` / network security config, so the dev HTTP URL cannot ship.
- Check whether speech_to_text needs a `<queries>` entry for `RecognitionService` (Android 11+) in the merged release manifest.
- The Play Data Safety form must declare the audio sent to the platform recognizer and the Gemini data sharing.
- Apple 1.2 and Play UGC: ship a report action with a block or filter path (AI replies are generated content).
- Settle the PrivacyInfo audio "linked" declaration together with the App Privacy form. Confirm SystemBootTime and DiskSpace through the Xcode privacy report on a Mac.
- Store knowledge files lack rules on Android backup exclusion, iOS minimum deployment target and export compliance. Check their "verified" dates (30-day window).

Security (round 2, LOW), both in `.github/scripts/check-mobile-secrets.sh`:
- A missing folder passes with exit 0 because of `|| true`. Add `[ -d "$dir" ] || exit 1`, or fail when grep exits with 2 or more.
- The `grep -v -F "$allowed:"` filter matches a substring anywhere in the line. Anchor it to the start of the line.
- Accepted residual risk (design frozen): an attacker with addresses in 4 or more networks, or one who sends 20 failures in total, can block new-source logins to one account for a lock window. Up to 5 known-good sources still get in.

Code (🟢):
- Re-dispatched deadline copies in `ChatStreamWorkers` are not cancelled by the original `ScheduledFuture.cancel`. Add a "stream done" check.
- The distinct-network count can double-count after a success. The `cleanSource = (pair == 1)` rule is strict. Pin both with tests in `AuthThrottleIntegrationTest`.
- The screenshot script enforces 250 KB while build.md says 100 KB. Reconcile them.
- Move `RETENTION_BATCH` up with the other constants. Add a test that the retention cron property parses.

Database and performance (LOW):
- Add `ix_usage_counters_day` if `usage_counters` grows past about 1M rows. The retention delete seq-scans it daily.
- `rememberSuccess` runs two autocommit statements. Wrap them in one transaction or an advisory lock if a hard cap is wanted.
- `deleteExpired` has no index on `window_start` or `locked_until`. The table is small, so this is fine.
- Login issues about 4 to 10 autocommit statements. Optionally wrap each phase in a `TransactionTemplate` or fold the `lockIfReached` calls into one statement.
- Backend verify took 5:07 locally against the 3:38 CI baseline. Check the CI duration.

UX and UI (LOW):
- The login "Don't have an account? Sign up" wraps to a lone "up" at 200% text. Use a Wrap, or split it into plain Text plus a TextButton.
- Gallery tile 2/2 shows art on a dark ground instead of `imageCanvas`. Verify the canvas path.
- The "Not sent. AI is busy..." line is about 12sp. Use the bodyMedium token.
- Check that a second 429 re-arms the countdown (`didUpdateWidget`). Keep the widget test for 48dp targets on Discard and Retry.
- Check that the limit banner is a liveRegion, since `_LimitNote` is now empty while the banner shows.
- `home_screen.dart:419-423` keeps its grouping memo in static mutable fields. Move it to instance state.
- Screenshots not opened by reviewers: the README set and `v1-profile-dark-text200-scrolled`.

## DESIGN_SYSTEM.md proposals for the owner (need human approval; the doc is not yet updated, and the code already uses them)
1. `imageCanvas` token: light paper behind transparent generated art in both themes.
2. Dark destructive verb uses an `errorContainer` / `onErrorContainer` fill. Light keeps `error` / `onError`.
3. `streamCaretWidth` token and a `destructiveOutlined` button variant (from earlier jobs).
4. Muted-countdown rule: a waiting action shows `onSurfaceVariant`, never the 38% disabled ink.

## Next steps
The orchestrator merges the branch to main and closes the job. The retro line for this job should note that a rework round occurred.

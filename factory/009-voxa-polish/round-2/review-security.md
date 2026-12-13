VERDICT: PASS

Scope: `git diff 4e2e00a..f7d8d4b` in .wt/009. All 3 round-1 LOW findings are fixed. The changes add no new holes.

### Round-1 findings: status
- **LOW 1 (non-literal proxy header): fixed.** `ClientIpResolver.isIpLiteral` (`ClientIpResolver.java:40-48`) accepts only text that Netty `NetUtil` validates as IPv4 or IPv6, with no DNS lookup. It rejects `[`, `%` zone ids, `ip:port` and anything over 45 chars, and otherwise falls back to `remoteAddr`. Netty comes in at compile scope through `spring-boot-starter-webflux`. The unit test and the HTTP integration test (rotating junk header values all lock the peer) cover the bypass.
- **LOW 2 (README): fixed.** `README.md:194-195` now says a known-good source passes "the per-network lock and both per-email ceilings", and that its own source lock still applies. This matches `bypassOrRefuse`: `cleanSource = pair == 1`, and only the pair row stays counted.
- **LOW 3 (grep gate scope): fixed.** The `*.g.dart` skip and the basename skip are gone. Only `<dir>/test/dev/no_ai_provider_test.dart` is filtered out, by its full path. I ran negative controls on throwaway files in the scratchpad:
  - the allowed twin alone: OK, exit 0
  - an `env.g.dart` containing `generativelanguage`: fails, exit 1
  - a `no_ai_provider_test.dart` at another path, with `m/` passed as the argument: fails, exit 1
  - the real `mobile/` folder: OK

### Error-release in LoginThrottle.begin: no lockout bypass
- `LoginThrottle.java:184-215`: on a `RuntimeException`, only the rows already in `counted` and the pair row are released, and the error is rethrown.
  - The row whose reserve threw is never released, so no attempt is ever given back twice.
  - `LoginFailureStore.release` (`:84-88`) decrements by 1, floors at 0, and does nothing to rows that are locked (`locked_until IS NULL`).
  - The error path ends before any password check, so the result is net zero: no guess is allowed and no lock is lifted.
- An attacker who could somehow cause database errors still could not reset counters or get extra guesses. In the worst case (the reserve committed but the call still threw), the row stays counted, which is the safe direction.
- If `bypassOrRefuse` itself throws (from `knownSource`), the pair row stays reserved. That is also the safe direction: at most one extra count for the window.

### Findings

**LOW 1 (non-blocking, existed before this round): the grep gate passes when the folder is missing**
- `.github/scripts/check-mobile-secrets.sh:16-19`: with `|| true`, a grep exit code of 2 counts as "no hits". `check-mobile-secrets.sh nonexist` prints OK and exits 0. The round-1 `if hits=$(grep ...)` version passed in the same way. CI always passes `mobile`, which exists after checkout, so the real risk is small.
- Fix: before the grep, add `[ -d "$dir" ] || { echo "::error::$dir not found"; exit 1; }`. Alternatively, capture grep's exit code and fail when it is 2 or higher.

**LOW 2 (non-blocking): the allow filter matches a substring anywhere in the hit line**
- `check-mobile-secrets.sh:19`: `grep -v -F "$allowed:"` also hides hits from paths such as `mobile/x/mobile/test/dev/no_ai_provider_test.dart`, and hits whose matched line contains that text. Both are very unlikely.
- Fix: anchor the filter to the start of the line, for example `grep -v "^${allowed//./\\.}:"`, or use `awk -F: '$1 != a'`.

## Recommendation
Merge. Both LOW items are hardening for a follow-up job.

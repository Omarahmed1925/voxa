VERDICT: PASS

Scope: `git diff main...HEAD` in .wt/009. Reviewed the login lockout (LoginThrottle, LoginFailureStore, V9, IpRateLimiter keys), the stream deadline, usage retention, the CI grep gate, README "Security decisions", logs, Android backup rules and PrivacyInfo.xcprivacy. I found no blocking holes. Every row reserve is one atomic upsert, so parallel attempts cannot pass any cap. Refused attempts give back what they reserved, so a refusal is never counted as a guess. Lock checks run before the password check. A known-good source can bypass a lock only when its own pair row is fresh (`pair == 1`), and its pair lock still applies. The known-good lookup runs on every network or email-wide refusal, so known and unknown emails get the same response and do the same work. Unknown emails still run the dummy BCrypt check. No email or IP is stored in clear: the keys are HMACs under separate HKDF keys, and the total row has a fixed tag distinct from any source key. Log lines use fixed labels only. X-Forwarded-For is still ignored unless `AUTH_TRUSTED_PROXY_HEADER` is set (right-most value, at most 64 chars).

### Findings

**LOW 1: a non-literal client address makes the source row and the network row the same row**
- `IpRateLimiter.java:256` (sourceKey) and `:266` (networkKey) both return `raw:<value>` when the value is not an IP literal. LoginThrottle.begin (`LoginThrottle.java:437,444`) then reserves the same row twice.
- Effect: each attempt counts 2 on that row, and `network == 1` is never true, so raw sources never count toward the distinct-network ceiling. This only happens when a trusted proxy header carries something like `ip:port` or `unknown`. If the port changes per connection, the per-source, per-network and per-address limits are all bypassed. The 20-attempt total cap per email still holds, so guessing stays bounded.
- Fix: in `ClientIpResolver.resolve`, fall back to `remoteAddr` when the header value is not an IP literal. Alternatively, give the raw network key its own prefix (for example `rawnet:`). Add one test with `1.2.3.4:5678` in the header.

**LOW 2: README understates what a known-good source can bypass**
- `README.md:194` says a known-good source "passes both ceilings". The code (`LoginThrottle.java:444-447`) also lets it pass the per-(email, network) lock.
- Fix: write "passes the network lock and both ceilings".

**LOW 3: the grep gate skips more files than the spec allows**
- `.github/scripts/check-mobile-secrets.sh:10` skips `*.g.dart` everywhere. That is generated code, which is where a key-embedding generator such as envied writes its output. It also skips `no_ai_provider_test.dart` by basename, so a file with that name anywhere under `mobile/` is skipped.
- Fix: limit the skip to `mobile/test/dev/no_ai_provider_test.dart` by path (for example, `grep` and then `grep -v` that path) and remove the `*.g.dart` skip, or justify keeping it in build.md.

### Accepted residual risk (design frozen by the orchestrator)
- An attacker with addresses in 4 or more /24 (IPv4) or /48 (IPv6) networks, or who sends 20 failures in total, can block logins to one account from **new** sources for one lock window (15 min, renewable by repeating the attack). Up to 5 known-good sources (30-day TTL) still get in. No path gives more guesses than: 5 per source, 10 per network, 20 per email in total, plus 1 per window from each clean known-good source.
- Someone who shares a known-good source's public IPv4 address or IPv6 /64 with the owner (NAT or CGNAT) gets 1 guess per window while the email lock holds, and during that lock gets 401 instead of 429. That reveals the email has an account that logged in from that address. This is inherent to the known-good design; documenting it is enough.

### Other areas checked, no issues
- Stream deadline: `ChatStreamService.java:281`. The unit is kept for both CANCELLED (deadline or SSE timeout) and LEFT_BY_CLIENT once `deltas > 0`, so a reply that runs past the deadline is still charged. Heartbeat uses `tryLock` (`:525`), and the bounded io queue re-dispatches deadlines, so a full queue cannot drop one.
- Usage retention: `UsageCounterRepository.deleteBefore` is a parameterized batched delete. `retentionDays` is limited to 1-3650 and today's row is never deleted.
- Android: `allowBackup="false"`, and the backup and data-extraction rules exclude `FlutterSecureStorage.xml` and `FlutterSecureKeyStorage.xml` for cloud backup and device transfer. PrivacyInfo: tracking is false, there are no tracking domains, and all 4 data types are linked, not tracking, and app functionality.
- Logs: the new throttle and retention log lines contain no email, IP, hash or token. Per build.md, the 2 `Bearer eyJ` lines in the Maven output come from intentional negative-control tests with throwaway Testcontainers users.
- V9 adds CHECK constraints on hash lengths (0 or 32 bytes). Account deletion deletes the account's known sources. The lockout rows are HMAC-only and expire within the window.

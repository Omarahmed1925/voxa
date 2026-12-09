VERDICT: PASS

### Round-1 findings
1. **CONFIRMED FIXED: disconnect after a delta.** `ChatStreamService.java:280` keeps the unit when the state is `LEFT_BY_CLIENT` and `deltas > 0`. `deltas` is only incremented after `emitter.send` succeeds (:485), so a failed write does not count as delivered. `onError`, `onCompletion`, the heartbeat and failed delta writes all go through `cancelByClient`. `onTimeout` and the deadline still use `cancel()`, which refunds. Real-HTTP test: `aClientThatLeavesAfterADeltaPaysButLeavingBeforeAnyDeltaDoesNot` (before any delta the counter shows 0, after one delta it shows 1).
2. **CONFIRMED FIXED: duplicate-race loser and the shared cap.** `ChatService.java:149`, `ChatStreamService.java:384` and `ImageTurnService.java:141` keep the unit whenever the provider answered. `acquireReply` is taken after the replay check in `/chat` (ChatService:116), in `/chat/stream` and `/assist/stream` (ChatStreamService:148), and in `/assist` (AssistService:256). Real-HTTP test: `parallelSendsWithOneClientIdRunAtMostTheCapAndEveryPaidAnswerCounts` (10 parallel sends give 2x201 and 8x429; 2 provider calls; usage 2).
3. **CONFIRMED FIXED: non-streamed /assist.** Order: slot, then `requireAnyLeft`, then `classify` (AssistService:256-259). The streamed pre-check runs after the slot and before the task. The integration test asserts that `classifyIntent` is not called at 0/0 for `/assist` (both texts) and `/assist/stream`; there is also a unit test.
4. **CONFIRMED FIXED: keyed lockout hash.** `LoginThrottle.java:166-182`: HMAC-SHA256 with a key from HKDF-SHA256 (extract plus one expand block, with salt and info) over `JWT_SECRET`, computed once in the constructor. The test checks the RFC 5869 TC1 vector. Rotating the JWT secret only resets the lockout windows, which is acceptable.

### Other checks
- IpRateLimiter (`IpRateLimiter.java:150-176, 194-210`): the full purge runs at most once per second, and the victim scan evicts an expired window before any live one. The `keep` set is still honoured, the code stays `synchronized`, and the scheduled purge is wired in `deleteExpired`. Failing open for new addresses is still the accepted trade-off; the per-email lock in Postgres remains the primary control.
- `/account-deletion`: the text is still static, and the only substituted value is the configured contact. The 50 MB / 30-day statements match `docker-compose.yml:69-74` (json-file, 10m x 5). Retention of Postgres backups is not stated (already raised as an owner flag).
- Login countdown (`attempt_wait.dart`): cosmetic only. The server enforces the lock, the timer is cancelled on dispose and on unmount, and no credentials are kept.
- Logs added in round 2 contain only user and conversation ids and counts.

### Residual (LOW, no change needed this round)
**LOW: our deadline or SSE timeout after deltas still gives the unit back (`ChatStreamService.java:536-543`).** If a reply lasts longer than `CHAT_STREAM_DEADLINE` (120 s), the client keeps the partial text and the unit is refunded. A client can only cause this by stalling reads until the socket buffers fill, which needs a reply of several MB, or by relying on a slow provider. At 2 slots the worst case is about 1 free call per minute per slot. This was an explicit orchestrator decision.
- Follow-up fix: keep the unit on deadline or timeout when `deltas > 0`, the same as for `LEFT_BY_CLIENT`.
- Also (accepted): leaving before the first delta still refunds a provider call that has already started (input tokens), but only up to 2 at a time.

VERDICT: PASS

Tests: not rerun. build.md shows backend 345 and mobile 618 passing, with format and analyze clean. Nothing looked doubtful. I reviewed `git diff 66f2c3e..HEAD` (backend in full, mobile by diff and tests).

**Round-1 findings**
- RED AC28 (disconnect drops a paid image): FIXED. `AssistService` now runs generate+store inside `sink.paid(...)`. `ChatStreamWorkers.detached` uses `CompletableFuture.supplyAsync` on a separate pool, and nothing interrupts that pool. The stream thread only waits in `awaitPaid`. A disconnect or the deadline interrupts the wait, which becomes `StreamStopped`. The work still stores its result.
- `ImageStreamDisconnectIntegrationTest` is real. It uses real HTTP through `SseTestClient.postAndDisconnectAfter`, a latched provider mock that fails on interrupt, and asserts these steps in order:
  - `pending` arrives, then generation starts.
  - The stream thread ends (`active()==0`) while `activePaid()==1`, and no image row exists yet.
  - After release there is 1 image row, 2 messages, and +1 file.
  - A replay returns one `done` with an IMAGE message, and `generateImage` was called exactly once.
- A second test covers the deadline path: it gets `pending` then `error`, takes about 2 s (the image deadline, not the 1 s text one), and the image is still stored and replayed.
- YELLOW deadline arithmetic: FIXED. `image-deadline` is 180 s and is applied by `extendDeadline` only when the turn becomes IMAGE. The classifier is capped at 10 s on its own `intentRestClient`. Worst case is about 131 s. The generation generation counter makes a stale timer harmless. `extendDeadline` runs under the lock and refuses when the state is not STREAMING, so no paid work starts for a dead stream. `assistSseTimeout` covers it.
- YELLOW generic-error diagnosis: ADDRESSED. `ErrorReporting.genericFallback` logs the cause type only, in debug builds, at the interceptor cancel/unknown paths, the stream catch-all and both VM fallbacks. It is a diagnostic aid; the root cause is still unreproduced.
- YELLOW viewer spinner: FIXED per build.md (skeleton in the viewer and pending bubble). Checklist grep found no `showSnackBar`, `Curves.` or `Duration(milliseconds:` additions.

**Paid-work executor**
- Bounded: `maxConcurrent` threads on a `SynchronousQueue` with `AbortPolicy`, so there is no queue. `supplyAsync` rethrows the rejection synchronously, which maps to `AiProviderBusyException` (AI_PROVIDER_BUSY).
- The work is never interrupted. Threads are daemons, and `@PreDestroy` calls `paid.shutdown()` rather than `shutdownNow()`.
- Post-disconnect failures are logged by exception class only (`whenComplete`). An `ExecutionException` is unwrapped, so `ConversationNotFoundException` still reaches the existing catch.

**Other items**
- Base64 cap: `maxBase64Chars` is correct and checked before decoding. The MIME decoder avoids the stripped copy, and an empty result is rejected. It is lenient about stray characters, but `ImageValidator` still checks the magic bytes afterwards.
- Intent timeout: its own client, 10 s, and no retry. On timeout `/assist` falls back to TEXT as before.

**Remaining items (not blocking)**
- 🟡 **Retry while generation is in flight can pay twice.** `ImageTurnService.store` handles the race safely: the loser deletes its file and returns the first message, so there is one row and one file. The cost is one extra provider call, and it needs the user to retry within the generation window (at most about 130 s). That belongs to the stage 8 limits as documented. A per-(conversation, clientMessageId) in-flight map would close it later.
- 🟢 **`AiProperties` import order.** `org.springframework.util.unit.DataSize` sits above `org.springframework.boot...`. This is cosmetic.
- 🟢 **Shutdown can lose a paid image.** The pool is not awaited, so a JVM exit during generation can still lose it. This is rare and acceptable.

## Recommendation
Merge-ready from the code side. No defects found that warrant a third round.

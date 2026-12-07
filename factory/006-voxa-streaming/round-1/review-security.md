VERDICT: PASS

### Findings
Nothing blocks the merge. I checked: the ASYNC and ERROR dispatch permit (the REQUEST dispatch is still authenticated, and the asyncDispatch and 401 tests cover it), owner-scoped `prepare` with the same 404 before anything streams, `error` events that carry only the fixed `ErrorCode` default message, provider failure labels only in logs, `toString` redaction on `Delta` and `ChatRequest`, log pins plus a real-stack log test with a negative control, the bounded pool with no queue, the idle timeout plus deadline plus explicit SSE timeout, `Cache-Control: no-store` and `X-Accel-Buffering: no`, dev triggers gated by `@Profile("dev-fake-ai & !prod")`, no Gemini key or host in `mobile/`, the stream error body decoded with a 16 KB / 10 s cap before AuthInterceptor, and `sameSessionReplayOnly` replay only on an error status.

**LOW 1: no per-user cap on concurrent streams.** `backend/src/main/java/com/omar/voxa/message/ChatStreamWorkers.java:296`, `ChatStreamService.java:181`
- Risk: one authenticated account can open all 32 slots (`CHAT_STREAM_MAX_CONCURRENT`). That starves other users (503) and spends Gemini quota. The non-streaming `/chat` has the same gap, and the spec defers per-user limits to stage 8.
- Fix (stage 8 or a follow-up): add a per-user in-flight counter, for example a `ConcurrentHashMap<UUID, AtomicInteger>` capped at 2 to 3. Over the cap, answer 503 `AI_PROVIDER_BUSY` before `workers.start`, and decrement in every terminal path.

**LOW 2: one shared timer thread can block on a session lock.** `ChatStreamService.java:282-309`
- Risk: `heartbeat()` and `deadlineReached()` call `lock.lock()` and then a blocking `emitter.send`. They run on the single timer thread for all streams. If one client stops reading while its worker holds the lock inside a blocked write, every other stream's heartbeat and deadline is delayed until Tomcat's write timeout. The impact is small: replies are only a few KB, so socket buffers rarely fill, and the provider idle timeout plus the SSE timeout still bound each stream.
- Fix: use `lock.tryLock()` in `heartbeat()` and skip the beat if the lock is busy. In `deadlineReached()`, do the CAS cancel without the lock and hand the `error` send to the stream worker, or use `tryLock` with a short timeout.

**INFO: replay ignores the content.** `ChatService.java` `prepare`/`storedExchange`
- A reused `clientMessageId` with different content returns the earlier stored exchange. The replay is scoped to the caller's own conversation, so only the caller can be affected. No action needed. Optionally log a mismatch flag (no content).

## Recommendation
Merge. Track LOW 1 with the stage 8 limits work. LOW 2 is a small hardening that can go in a follow-up.

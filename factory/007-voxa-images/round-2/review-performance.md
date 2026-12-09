VERDICT: PASS

No blocking issues. Round 1 advisories are resolved or bounded. Two LOW notes remain.

Round 1 advisories, checked against the new code:
- Deadline arithmetic: fixed. Classify 10 s (`intent-timeout`), then image 60 s, 0.5 s backoff, retry 60 s, about 131 s worst case. That is inside the 180 s `image-deadline`. SSE timeout is 210 s via `assistSseTimeout`. `extendDeadline` only moves the deadline later, and the generation counter makes a stale timer a no-op.
- Base64 copies: fixed. `GeminiProvider.java:~304-318` rejects oversized text by length (`maxBase64Chars`, with MIME CRLF slack) before decoding. `getMimeDecoder()` removes the regex-stripped copy. The remaining copies are the JSON tree plus the decoded byte[], and the length check bounds both.
- Bubble decode: fixed. `image_bubble.dart:~133` passes `cacheWidth` of `constraints.maxWidth * DPR` through `LayoutBuilder`. The viewer still decodes at full size, which is fine for one image.
- Worker pool hold time: bounded, see LOW 1.

Findings:
- LOW (pool sizing): the `paid` pool (`ChatStreamWorkers.java`) is `maxConcurrent` (32) threads with a SynchronousQueue, matching the stream pool. A full pool gives 503 AI_PROVIDER_BUSY, which is the right bound. Worst case is 32 streams plus 32 detached image threads, all platform threads. Because a client disconnect no longer stops the work, a user who disconnects and retries repeatedly can hold paid threads for up to about 130 s each. The replay by `clientMessageId` limits duplicate paid calls. A per-user in-flight cap is optional follow-up (backend-performance.md, bounded pools).
- LOW (Hikari): Hikari is at its default of 10 connections (`application.yml:18`, no pool size set), well below 32+32 threads. This is safe only if `generate()` holds no transaction or connection across the 60 s provider calls. `ImageTurnService` has no `@Transactional` on `generate`, and `store` is a short write, so connections are held briefly. Keep it that way. Set `maximum-pool-size` explicitly if image traffic grows (database.md, pool sizing).

Mobile:
- Shimmer is scoped to the single `ApiImage` placeholder (`AppSkeleton` with `Skeleton.leaf`). There is no list-level setState and no rebuild of the chat list.
- Reduced motion is respected: the tile is still, with an hourglass mark. The spinner was removed, so there is one fewer per-frame animation.
- The viewer placeholder is a fixed-aspect tile and is cheap.

Applied rules: backend-performance.md (timeouts, bounded pools without queues, async work, streaming); database.md (connection pool); flutter-conventions.md Performance (decode sizing, builder lists, reduced motion).

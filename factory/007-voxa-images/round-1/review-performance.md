VERDICT: PASS

No blocking issues. Advisory items below (none need a rework round).

**LOW: worst-case image turn can exceed the 120 s stream deadline**
- `GeminiProvider.java:280-296`, `application.yml:55,65`: classify 30 s + image 60 s + 0.5 s backoff + retry 60 s is about 150 s. build.md already notes this, and the image is still stored (AC28). The client sees AI_PROVIDER_ERROR while the image later appears in the Gallery. Fix (optional): cap total image time, or lower the image timeout to 45 s when a retry is possible.

**LOW: base64 handling makes about 3 copies of the bytes**
- `GeminiProvider.java:298`: the JSON tree, the whitespace-stripped String (`WHITESPACE.replaceAll`) and the decoded byte[] exist at once. Roughly 3-4x the image size per concurrent turn. This is fine at a few MB per image. Use `Base64.getMimeDecoder()` to skip the regex copy, and keep the validator's max-size cap enforced before the decode.

**LOW: long image turns hold a stream thread**
- Each image turn holds an SSE stream thread for up to about 2 min. Heartbeats keep it open. Confirm the stream executor is bounded and that image turns are not unbounded per user. A per-user cap on in-flight turns would help (backend-performance.md, async and pool rules).

**LOW: Gallery decode sizing and memory**
- `gallery_screen.dart:299` is correct: `SliverGrid.builder` with `cacheWidth` set to tile width times DPR. Good.
- `image_bubble.dart:133` has no `cacheWidth`, so each bubble decodes the full-size image (about 1024 px or more). Pass `cacheWidth` of bubble width times DPR. The flutter ImageCache default is 100 MB, so a chat full of bubbles will evict often.
- `image_viewer.dart:153` decodes at full size, which is acceptable for one viewer. The Hero shares the cache key only if sizes match, so a tile-to-viewer transition decodes twice (expected).
- `app_image_cache_manager.dart`: disk cache is capped at 300 objects and 30 days, which is sensible. The memory cache is cleared on logout.

**Passes**
- Bytes are streamed as a `Resource` with no byte[] copy. Cache-Control is `private, immutable`, with an ETag and a 304 path. `image()` does one indexed owner-scoped lookup.
- List endpoint: default 30, max 50, keyset on (created_at, id) using `ix_images_user_created`. The size+1 trick gives `hasMore`, with one join to message and no N+1. Cost: one extra `findByIdAndUserId` for the cursor, which is negligible.
- Image timeout is its own 60 s `RestClient`. The retry is on 5xx only, and classification has no retry (fallback to text).
- Placeholder shimmer is scoped inside `ApiImage`'s `AnimatedSwitcher` per tile. Duration goes through `AppMotion.resolve` (reduced motion is respected). No list-level setState.

Applied rules: backend-performance.md (pagination, streaming responses, caching headers, timeouts); flutter-conventions.md Performance (builder lists, decode sizing, reduced motion).

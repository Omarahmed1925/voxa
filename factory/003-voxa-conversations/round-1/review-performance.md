VERDICT: PASS

No blocking performance issues. Two low-severity notes, neither needs a fix before merge.

### Findings

- LOW: `home_screen.dart:~417` rebuilds the grouped entries list (`_entries()`) on every build. The list is capped by what has been paged in, and `ListView.builder` is lazy, so the cost is O(n) per state change. Fix later, only if the lists get large: memoize on `state.items` identity.
- LOW: the five bundled TTFs total about 400 KB (Sans x3 about 86 KB each, Serif x2 about 70 KB each). That is acceptable for an app. If APK size matters later, drop the unused weights or the Serif italic.

### Checked and OK

- Backend list endpoint (`ConversationRepository.java:20`, `ConversationService.java:36`):
  - It returns a `Slice`, so there is no COUNT query.
  - `order by updated_at desc, id desc` matches `ix_conversations_user_updated (user_id, updated_at DESC, id DESC)` from V3, so there is no sort step.
  - `size` is capped by `@Min(1) @Max(MAX_PAGE_SIZE)` (max 50) and `page >= 0`.
  - The service method is `@Transactional(readOnly = true)`.
  - There are no associations, so no N+1.
  - Delete is a single statement with no read first.
- Mobile infinite scroll (`conversations_view_model.dart:148-176`):
  - `loadMore` is guarded by `loadMore != idle` and `hasNext`, so a fast scroll can't send duplicate requests.
  - A failed page stops further requests until the user taps Retry.
  - A generation check drops stale responses after a refresh.
  - Rows are de-duplicated by id when pages are appended, and on the first page via `_dedupe`.
  - The prefetch trigger fires when `extentAfter < viewportDimension`, which is about one screen ahead.
- Rebuild scope:
  - The list is a lazy `ListView.builder` with `ValueKey(conversation.id)` on each row.
  - `setState` for the FAB extend/collapse is only called when the value changes.
  - No per-frame `setState` sits on the list parent.
- Skeleton (`app_skeleton.dart:12-16`): shimmer is replaced by a solid tone when `AppMotion.reduced` is true.
- Token cache (`cached_token_storage.dart`):
  - The in-memory cache is read-through, so secure storage is hit once per token per run.
  - Writes go to the inner storage first, then the cache. The cache is cleared on a failed write, and `clear()` clears it first.

### Applied Rules
- [backend] Paginate every list endpoint, with a default and a max (knowledge/backend-performance.md)
- [db] Index matches the query's filter and order; no unbounded queries (knowledge/database.md)
- [flutter] Lazy lists, no `setState` per frame, reduced-motion respected (ui-system.md §7)

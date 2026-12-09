VERDICT: PASS

No defects. Notes only (none block):

- In-flight cap (`InFlightLimits`): one `ConcurrentHashMap<UUID,Integer>` with atomic `compute` and `computeIfPresent`. It locks one bin, so users don't contend with each other. An entry exists only while a call runs, so the map is bounded. `Slot.release` is idempotent (CAS). No leak paths:
  - `ChatService.chat` and `AssistService.assist` release in `finally`.
  - `ChatStreamService` releases if `preflight` throws, and in the session's `finally` at settle.
- `IpRateLimiter`: at the 10,000-key cap the full purge runs at most once per second (O(n), about 10k iterations, under the existing `synchronized`). In between, the victim scan is O(n) but exits at the first expired window. A flood of new addresses at the cap costs about one 10k scan per attempt, bounded and in-memory. That is acceptable at a single node and unchanged in kind from round 1. If it ever shows up in profiles, an expiry-ordered structure would make it O(1). Not needed now. The scheduled `purgeExpired` runs every 10 min, which is cheap.
- HMAC/HKDF: HKDF runs once, in the `LoginThrottle` constructor, and the `SecretKeySpec` is reused. Each login costs one `Mac.getInstance` plus `doFinal`, which is microseconds, far below the bcrypt and DB upsert cost. A cached `Mac` is not worth the thread-safety risk.
- Mobile countdown: `AttemptWait` runs one `Timer.periodic(1s)` per screen. It is cancelled on completion, on re-throttle and in `dispose`, with a `mounted` guard. `setState` fires only when the minute text changes, once a minute, plus once at the end. `_TurnActions` has one periodic timer or one one-shot reset timer, both cancelled in `dispose`. The per-second `setState(() => _wait--)` rebuilds only that small action widget, not the list. Minor: the 1 s ticks in `_TurnActions` could skip rebuilds the same way, but the cost is trivial.
- docker-compose: json-file `max-size` 10m, `max-file` 5 caps log disk use at 50 MB. This is the right fix.

Applied rules: backend-performance (bounded in-memory state, no unbounded growth, O(1) hot-path locking); flutter-conventions Performance (dispose timers, narrow rebuild scope).

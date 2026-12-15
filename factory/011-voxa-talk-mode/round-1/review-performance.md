VERDICT: PASS

No blocking items. Non-blocking notes:

- LOW, `mobile/lib/presentation/screens/talk/talk_parts.dart:607`: `TalkNotice` uses `ref.watch(provider)` on the whole state. It only shows in the error and limit phases, so the cost is negligible. Fix (optional): `select` on `phase`, `problem`, `retryAfterSeconds` and `limitResetsAt`.
- LOW, `talk_parts.dart:502`: `ShaderMask` fades the scrolled reply edge, and the mask repaints on each reply delta. This is acceptable for a bounded text block. Fix (optional): wrap it in a `RepaintBoundary`.

Checked and fine:
- Reply text streams through a `ValueListenable` (`_ReplyBlock`), and the transcript is watched with `select`.
- `talk_screen.dart:130-132` watches `phase` only.
- `talk_view_model.dart:641-651` feeds only the new delta (`substring(_fed)`) to `_segmenter.add`, so there is no whole-reply re-segmentation.
- The sentence queue is capped at `maxQueued` (`:659`) and cleared on reset (`:537`, `:700`, `:821`).
- Timers (`_micTimer`, `_gap`, retry timer) and the mic subscription are cancelled in dispose and close paths.
- No `AnimationController` in the talk screens (grep), so there is no animation rebuild or `RepaintBoundary` concern.

Not run: profiler, DevTools frame timing, `flutter test`, on-device jank checks. This is a static read only. I read `talk_parts.dart` and `talk_view_model.dart` only in grep excerpts, and I did not read `sentence_segmenter.dart` internals.

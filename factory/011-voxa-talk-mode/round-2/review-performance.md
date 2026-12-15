VERDICT: PASS

No issues. Round-1 items are resolved and I found no regressions.

- TalkNotice: `select` on a record of 7 fields. Records compare by value, so the notice no longer rebuilds on words or turn count. `ref.read` after the watch returns current state.
- RepaintBoundary wraps the ShaderMask fade, so the mask repaint stays in its own layer.
- `_retryWait` is a one-shot Timer. It is cancelled when it is reset and in the teardown at talk_view_model.dart:831. It does not leak and does not tick state.
- `_RetryButton` still owns a 1s periodic timer (a leaf widget, so setState rebuilds only the button). It cancels itself at 0. Confirm `dispose` also cancels it (unchanged code).

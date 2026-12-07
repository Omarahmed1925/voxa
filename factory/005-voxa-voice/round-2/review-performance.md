VERDICT: PASS

### Round-1 findings, verified

- MEDIUM (whole-screen rebuild per partial): fixed. `assistant_screen.dart:219-221` now watches `voiceProvider.select((v) => (v.phase, v.unavailable))`. A record has value equality, so the screen rebuilds only when one of those two fields changes. `micModeFor` takes `phase` and `unavailable` rather than the whole state. The transcript is read only inside a `Consumer` that wraps `VoiceStatusPanel`, so partials rebuild the panel alone.
- Rebuild-scope test (`voice_controls_test.dart:345`): meaningful. It records every dirtied element through `debugOnRebuildDirtyWidget` during a partial. It asserts that `VoiceStatusPanel` rebuilt, and that `AssistantScreen`, `ListView`, `_Bubble` and `TextField` did not. It also checks widget identity for the list and the composer. Round-1 code watched the whole `VoiceState` in `AssistantScreen.build`, so `AssistantScreen` would have appeared in `rebuilt` and the test would have failed.
- LOW (RepaintBoundary): fixed. `voice_controls.dart:~219` wraps the pulse in `RepaintBoundary` and drives a `ScaleTransition` from the controller. There is no `AnimatedBuilder` or `setState`, so nothing rebuilds per tick, and the animation is a transform with no layout. The reduced-motion branch is still static. A test asserts the boundary is an ancestor of the ring.

### Round-2 side changes, no new cost

- `SpeechToTextInput.initialize` dedupes overlapping calls with one in-flight `Future`, which is cleared on completion. This avoids a duplicate plugin init and OS prompt.
- `voice_view_model.dart`: the tap-while-speaking path now claims the phase before its first await, so `_begin` runs only once. `_releaseRecognizer` consolidates `_closeSession` and `_input.cancel()`. Every session end now cancels the recognizer, which is idempotent and fires once per session. There are no new timers, listeners or subscriptions. The state-copy frequency is unchanged.
- The extra `state._copy` on the speaking-to-listening transition is a single event and affects only `phase` and `transcript`.

No new findings.

### Applied Rules
- [flutter] Scope rebuilds with `select` / small Consumers (knowledge/flutter-conventions.md, Performance)
- [flutter] `RepaintBoundary` on animated subtrees; animate transforms, not layout (ui-system §7)

VERDICT: CHANGES

### Findings

**MEDIUM: whole screen rebuilds on every partial transcript**
- Location: `mobile/lib/presentation/screens/assistant_screen.dart:219` (`final voice = ref.watch(voiceProvider)`), state updated per partial at `mobile/lib/presentation/providers/voice_view_model.dart:242` (`state._copy(transcript: text)`).
- Impact: each partial (several per second while speaking) rebuilds the Scaffold, LayoutBuilder, `_body(chat)` (the message list) and the Composer. Nothing in them depends on `transcript`. Only `VoiceStatusPanel` does.
- Fix: use `ref.watch(voiceProvider.select(...))` in the screen for the fields it needs (`phase`, `capturing`, `composerText`). Move the transcript read into `VoiceStatusPanel` as a `Consumer` with its own `select`. Alternatively, keep the transcript in a separate provider. Rule: flutter-conventions Performance, "scope rebuilds, use select".

**LOW: no RepaintBoundary on the pulsing mic button**
- Location: `mobile/lib/presentation/screens/voice/voice_controls.dart:121-150`.
- The controller itself is fine: a single controller, started only in listening mode, stopped under `AppMotion.reduced`, and disposed. But the pulse repaints without isolation, next to the composer `TextField`.
- Fix: wrap the animated pulse subtree in `RepaintBoundary` (ui-system §7). Animate with `ScaleTransition`/`FadeTransition` driven by the controller, not by layout.

### Checked, no issue
- STT: `speechInputProvider` is one `SpeechToTextInput` instance, and the plugin is initialized once and only on the first mic tap (lazy). Startup cost is unaffected.
- Lifecycle: the VM stops input and output on dispose and on background (`voice_view_model.dart:226, 267, 371, 411`).
- TTS: one utterance at a time (`awaitSpeakCompletion`). Text is capped at 4000 characters by `speakableText`. Listening and speaking are mutually exclusive, so no queue builds up.
- No sound-level callback is used, so there is no high-frequency rebuild from it.
- Packages: `speech_to_text`, `flutter_tts` and `permission_handler` are small native plugins, roughly under 1 MB combined. I did not measure the APK, so this is an estimate.

### Applied Rules
- [flutter] Scope rebuilds with `select` / small Consumers (knowledge/flutter-conventions.md, Performance)
- [flutter] `RepaintBoundary` on animated subtrees, reduced motion respected (ui-system §7)

## Recommendation
Narrow the `voiceProvider` watch and move the transcript read into the status panel. Add the RepaintBoundary. Both changes are small.

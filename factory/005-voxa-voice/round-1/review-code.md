VERDICT: PASS

No blocking issues. build.md shows format, analyze and 478 tests passing, so I did not rerun them.

### Non-blocking findings

**🟡 Double tap while speaking can run `_begin` twice**
- Location: `voice_view_model.dart:158-165` (`onMicTap`, `speaking` case).
- `stopSpeaking()` sets the phase to idle at once, then awaits `_output.stop()`. A second tap in that gap sees `idle`, passes the `_awaitingReply` check and calls `_begin()` again.
- Impact is small. The later `_listen` is guarded by `phase == requestingPermission`, so only one session starts. A permission or initialize call can still run twice.
- Fix: set the phase to `requestingPermission` before the first `await`, or guard `_begin` with an in-flight flag.

**🟡 `SpeechToTextInput.initialize` is guarded only by `_ready`**
- Location: `speech_to_text_input.dart:69-79`.
- Two overlapping calls would both call `_speech.initialize`. The VM's phase guard prevents this today, but the data layer does not enforce "initialized once" itself. A cached `Future` would.

**🟢 Spoken-reply detection**
- Location: `voice_view_model.dart:334-344`.
- It checks the last message's id against the previous state, which is correct. It would skip a reply that arrives together with a history reload. This is acceptable because history is never spoken.

**🟢 `Curves.easeOutCubic`**
- Location: `assistant_screen.dart:107`.
- It was already in the base commit (blame 91256a40), not added by this job. Move it to a motion token when the file is next touched.

### Checks requested

- **Layering:** pass.
  - `domain/voice` holds only interfaces and a pure `speakableText`, with no plugin imports.
  - Adapters in `data/voice` are wired only in `core/di/providers.dart`.
  - The VM reads the interfaces through providers.
  - `permission_handler` is used only in data adapters.
- **State machine:** sound.
  - Every `await` is followed by `ref.mounted` and phase checks.
  - `_sessionDone` and `_closeSession` make finish and fail idempotent.
  - The utterance counter stops a stale `speak()` completion from resetting the phase.
  - `_listen` stops TTS first, and `_speakReply` refuses to speak while capturing.
  - Dispose cancels the session, timers and TTS.
  - The finalize (3 s) and max-listening (75 s) timers are always cancelled.
- **Final transcript:** it goes through `ChatViewModel.send`, and a failed send keeps the text as a composer draft. Over-limit text goes to the composer instead of being truncated.
- **AppToast:** safe. The stacked layout applies only with an action and text scale ≥ 1.3. The default Row layout is unchanged, and `app_toast_test` covers the large-text case. Existing action callers (e.g. Retry) only gain a stacked layout at large text.
- **AppDialog `dismissLabel`:** it defaults to `cancelLabel`, so existing callers are unchanged. It is plumbed through `confirm` and `AppDialogFrame`, and `app_dialog_test` has a test for it.
- **Dev demo:** `lib/dev/main_voice_demo.dart` is a separate entry point, like the existing `main_specimen`. `lib/main.dart` does not import it. The only reference is a README note marked "development only".
- **Gradle:** `compileSdk 37` is justified, because the permission_handler_android AAR metadata requires it. `targetSdk` stays at 36 and the comment says so. `kotlin.incremental=false` is a documented workaround for the Windows cross-drive KGP cache error. It slows Kotlin builds and should be revisited when the plugins update. Fine as is.
- **UI checklist:** no `showSnackBar`, no `Duration(milliseconds:` literals or new `Curves` in the new code, no `flutter/material` imports (the VM imports `flutter/widgets` for `AppLifecycleState` only), no page-level spinner. Overflow tests at 320 and 1280 dp, text scale 1.0 and 2.0, light and dark are listed in `voice_controls_test`.

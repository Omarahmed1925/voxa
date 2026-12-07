## Implementation Summary (round 2; round 1 below, visual loop PASS 90)

### Files Changed (mobile unless noted)
- `pubspec.yaml/.lock`: speech_to_text ^7.5.0, flutter_tts ^4.2.5, permission_handler ^13.1.1, shared_preferences ^2.5.6
- `android/app/src/main/AndroidManifest.xml` (RECORD_AUDIO; `<queries>` RecognitionService + TTS_SERVICE; no BLUETOOTH*), `android/app/build.gradle.kts` (compileSdk 36→37, targetSdk stays 36), `android/gradle.properties` (`kotlin.incremental=false`), `ios/Runner/Info.plist` (2 usage strings)
- `lib/domain/voice/` speech_input, speech_output, app_settings_opener, tts_preference_store, speakable_text
- `lib/data/voice/` speech_to_text_input, flutter_tts_output, permission_handler_settings_opener, shared_prefs_tts_preference_store; `core/di/providers.dart`
- `presentation/providers/voice_view_model.dart`, `tts_preference_view_model.dart`; `screens/assistant_screen.dart`; `screens/voice/voice_controls.dart`
- `core/theme/app_sizes.dart` (composerAction 56, micRing 68, transcriptMaxLines 4, voicePanelMaxHeightFactor 0.3); `widgets/app_dialog.dart` (`dismissLabel`); `widgets/app_toast.dart` (action under the message from 1.3× text)
- `lib/dev/main_voice_demo.dart` (dev-only scripted voice for screenshots); `README.md` (voice section, Pending before release)

### Tests Added/Updated
- `voice_view_model_test` (39): rationale/Continue/Not now, granted, denied → ask again, permanently denied → Settings, unavailable, partials, stop→final→one send, finalizing taps ignored + timeout, pause, blank, 4 error kinds, >4000 to composer, mic blocked while awaitingReply, toString, spoken once, typed sends spoken, no history/older pages, failed→Retry, TTS off, Markdown, stop rules (mic, toggle, Stop, inactive/hidden/paused, dispose), default ON, real SharedPreferences restart
- `voice_controls_test` (29): every mic state icon/tooltip/semantics, slot swap, dialog flow, Open settings → opener, toasts, speaking strip, toggle + persistence + polite announcement, leave/background, pulse vs reduced-motion static ring, 48/56dp, overflow 320/1280 × 1.0/2.0 × light/dark incl. keyboard open
- `voice_log_capture_test`: voice round trip via real Dio stack (503 echoing the words), event/state toString logged; negative control with a logging recognizer
- `speech_to_text_input_test`, `speakable_text_test`, `app_dialog_test` (+1), `app_toast_test` (+1 large-text action); `assistant_screen_test` moved its pump to `helpers/assistant_harness.dart`, empty state now expects the mic

### Package checks (ui-system.md §10; pub.dev 2026-12-07)
| Package | Release / publisher / points | Toolchain | Probe |
|---|---|---|---|
| speech_to_text 7.5.0 | 2026-09-14, csdcorp.com, 150 | Flutter ≥3.44, built-in Kotlin | compiles |
| flutter_tts 4.2.5 | 2026-01-05, eyedeadevelopment.com, 150 | applies KGP (Flutter warns: future failure); iOS CocoaPods only | compiles |
| permission_handler 13.1.1 | 2026-12-07, baseflow.com, 160 | android module needs compileSdk 37 | compiles after 37 |
| shared_preferences 2.5.6 | 2026-10-05, flutter.dev, 160 | Flutter ≥3.41 | compiles |
No fallback to 7.4.0/13.0.2 was needed. Build issues found and fixed: (1) KGP plugins (flutter_tts, shared_preferences_android) failed `compileDebugKotlin` with "Could not close incremental caches … already registered" (reproduced twice; pub cache on C:, project on F:); `kotlin.incremental=false` fixes it. (2) AAR metadata: permission_handler_android requires compileSdk ≥ 37; Gradle auto-installed SDK Platform 37 (rev 2). `flutter build apk --debug` ✓; merged manifest has RECORD_AUDIO and no Bluetooth permissions.

### Implementation Notes
- Slot: mic (56dp, as tall as the field) when the field is empty, Send with text. Kept after the self-check: in the shots the mic is the clear focal action, and a separate big mic above the composer would cost chat height at 200%/keyboard open. Notices use AppToast; the rationale uses AppDialog.confirm ("Not now"/"Continue").
- Recognition: on-device requested on Android (plugin falls back; an on-device language error switches to the standard recognizer for the rest of the run). Not requested on iOS: the plugin cannot check support first, and its unsupported path fails the listen call. README documents Google/Apple audio and the Data safety owner decision.
- `tts.stop()` before every listen; `done` = end of utterance, `notListening` = finalizing (3 s fallback to the last partial); plugin initialized once; `debugLogging` off; transcripts never logged.
- Reply speaking: a new last assistant message after a state with a reply in flight (this session's typed, voiced or Retry sends). Speech text: Markdown markers stripped, cut at 4000 chars (Android `getMaxSpeechInputLength`; the research gave no figure).
- Pulse reuses `AppMotion.skeletonCycle` + `standard` curve; no new motion token.
- **iOS cannot be built on this Windows host**: Info.plist, `Permission.speech` and the TTS audio category are unverified.
- Real plugins on the emulator (`lib/main.dart`): OS RECORD_AUDIO prompt shown, no Bluetooth prompt; the Google recognizer started and returned no-match (no speech reaches the emulator), so word recognition is **unverified**; flutter_tts ran (logcat utterance start/complete), audio **unverified**; logcat held no message text.

### Proposed DESIGN_SYSTEM.md additions (owner approval; file not edited)
- §7 row `MicButton` / voice panel: "56dp filled primary circle in the composer's action slot (shared with Send). States: mic, spinner (starting/finishing), stop inside a primaryContainer ring pulsing to 68dp over the skeleton cycle (static at 68dp with reduced motion), greyed mic while a reply is pending, tonal mic-off when unavailable. Voice panel above the composer on surfaceContainer: 'Listening' label (labelLarge, primary) over the live transcript (bodyLarge, 4 lines then scrolls) or 'Reading the reply aloud' + Stop."
- §7 `AppDialog.confirm`: "the leading action may be renamed (e.g. 'Not now' on a permission rationale)". §7 `AppToast`: "from 1.3× text the action sits under the message". §4 tokens: composer action 56, mic ring 68.

### Round 2 (performance CHANGES + code/UX notes)
- MEDIUM rebuilds: `assistant_screen.dart` watches `voiceProvider.select((v) => (v.phase, v.unavailable))`; the live transcript is read only by a `Consumer` around `VoiceStatusPanel`. `micModeFor(phase, unavailable:, awaitingReply:)`. Test `a partial transcript rebuilds the status panel only` records every rebuilt element (`debugOnRebuildDirtyWidget`): no AssistantScreen, ListView, `_Bubble` or TextField; fails on the round 1 code.
- LOW pulse: ring is `RepaintBoundary` > `ScaleTransition` (same tween + `standard` curve as before, no per-tick rebuild); asserted in the pulse test (fails on round 1).
- Double tap: mic tap while speaking sets `requestingPermission` before awaiting `tts.stop()`, so `_begin` runs once (tests: double tap speaking/idle, 1 permission/initialize/listen call). `SpeechToTextInput.initialize` shares one in-flight future (test with a gated plugin + mocked permission channel: 1 OS request, 1 plugin init).
- Recognizer release: round 1 cancelled only on errors and lifecycle; now every session end (final, ended, no-match, error, blank, finalize timeout, max listening) calls `_releaseRecognizer()` → `input.cancel()` (7 tests). On Android the plugin's cancel is a no-op once the recognizer stopped itself, so this only closes paths where it had not. The green chip in `v1-real-nospeech` is Android's privacy indicator, which stays a few seconds after the mic is released; not re-verified on the device this round.
- Visuals: no pixel change intended (same scale math, same widgets), so no v2 shots; emulator and Docker untouched.

### Acceptance Criteria Status
- ✓ 1-9, 12 by unit/widget/log tests above; ✓ 10 (manifest, plist, pub get, analyze, test, debug APK; iOS unbuilt)
- ✓ 11 visual loop: 41 real screenshots and self-check fixes in [`evidence/README.md`](evidence/README.md); reviewer-ui iteration 1 PASS 90

### Test output, round 2 (`dart format --set-exit-if-changed`, `flutter analyze`, `flutter test`)
```
Formatted 173 files (0 changed) in 0.35 seconds.
No issues found! (ran in 2.3s)
00:19 +489: .../voice_controls_test.dart: fits: listening, speaking, keyboard at Size(1280.0, 800.0), text x2.0, dark
00:19 +490: All tests passed!
```

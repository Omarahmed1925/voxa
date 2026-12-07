# Spec 005-voxa-voice: Voice input (STT) and spoken replies (TTS)

Stage 5 of `docs/voxa-spec.md` (build order step 5; "Mobile screens" Assistant bullets; Tech: speech_to_text, flutter_tts). Stacked on 004 (Assistant screen, `ChatViewModel`) which is stacked on 003. Release: no. Flutter UI job: visual loop applies.

## User story
As a signed-in user on the Assistant screen, I tap a big mic button, speak, see my words appear live, and the final text is sent like a typed message. The reply is read aloud, and I can turn that off in the app bar. If voice is not possible (permission, device, network), I get a clear message and keep using the text box.

## Scope and non-goals
- In scope: mic button, live transcript, send via the existing path, TTS of assistant replies, TTS toggle, permission flows, platform config, tests, README note.
- Not in scope: streaming replies (stage 6), images (stage 7), any backend change, any AI call from the app, wake word, voice selection or speech-rate settings, speaking old history messages, recording or storing audio, saving transcripts anywhere except the normal chat send.
- `mobile/DESIGN_SYSTEM.md` is NOT edited. If the mic button or listening states need a new component entry, the builder writes the exact proposed addition in `build.md` under "Proposed DESIGN_SYSTEM.md additions" for owner approval. Until approved, use existing tokens and widgets (`AppSizes`, `AppSpacing`, `AppMotion`, `AppToast`, `AppDialog`, theme colour roles). New numeric sizes go in `AppSizes` like 004 did, noted in `build.md`.

## Architecture (Clean Architecture + MVVM, see `.claude/skills/flutter/SKILL.md`)
No plugin call in a widget or view model; plugins live only in the data layer.
- `domain/` (or `core/voice/`; follow where `chat_repo` lives): `SpeechInput` and `SpeechOutput` interfaces.
  - `SpeechInput`: `Future<SpeechAvailability> initialize()` (available, permissionDenied, permissionPermanentlyDenied, unavailable), `Stream<SpeechEvent> listen({localeId})` emitting partial, final, error (`noSpeech`, `networkRequired`, `unavailable`, `other`) and a status end, `Future<void> stop()` (finalize), `Future<void> cancel()`. Event types carry transcript text only in partial/final.
  - `SpeechOutput`: `Future<void> speak(String text)`, `Future<void> stop()`, `Stream<bool> isSpeaking` (or a completion future), `Future<bool> get isAvailable`.
  - A settings-opener (`openAppSettings`) sits behind a small interface too, so tests do not call the plugin.
- `data/`: `SpeechToTextInput` (speech_to_text) and `FlutterTtsOutput` (flutter_tts) implementations, mapping plugin errors to the enums above. Providers in `core/di/providers.dart`; tests override them with fakes (`FakeSpeechInput`, `FakeSpeechOutput`, fake settings opener in `test/helpers/`).
- TTS preference: `TtsPreference` store (read/write bool, default ON) behind an interface; persisted with the storage the researcher recommends (shared_preferences is not yet a dependency; plain `SharedPreferences` is fine for a non-secret bool, do not use secure storage for it). Per-device, not per-user, and it survives restart.
- `presentation/providers/voice_view_model.dart`: `VoiceViewModel` (Riverpod, `autoDispose`, family by conversationId or screen-scoped) owning the state machine below. It calls `ChatViewModel.send(text)` (the stage-4 send path: same validation, optimistic bubble, retry); it never talks to the repository itself.
- Speaking replies: the voice view model listens to the chat state and speaks the assistant message that arrives as the result of a send made in this screen session (never history loaded on open, never paged-in older messages). Both typed and voiced sends are read aloud when TTS is ON. Text over a sane limit is truncated for speech only (flutter_tts has a per-call limit; builder takes the value from the research file).

## Voice state machine
`idle -> requestingPermission -> listening(partial) -> finalizing -> sending -> speaking -> idle`
- idle -> requestingPermission: mic tapped. First time (never asked) show a pre-prompt rationale (`AppDialog`: why the mic and speech recognition are needed, buttons "Not now" / "Continue") before the OS prompt. If already granted, skip straight on.
- requestingPermission -> listening: granted and recognizer available. -> `permissionDenied` (can ask again later; inline message plus the rationale again on next tap), `permanentlyDenied` (message with an "Open settings" action), `unavailable` (message: voice input is not available on this device, type instead; mic button disabled-looking but still announces why).
- listening: partial transcript updates live. Ends on final result, user tap on mic (stop and finalize), or a platform timeout. Tap while finalizing is ignored.
- finalizing -> sending: non-blank final transcript (after `MessageRules` checks incl. 4000-char max; over-long is truncated NOT silently: shown in the composer for the user to edit instead of sent). -> idle with the "no speech detected" message when blank.
- sending: `ChatViewModel.send(text)`. If a reply is already pending (`awaitingReply`), the mic is disabled. On failure the normal failed-bubble Retry from 004 applies (no new UI).
- speaking: reply read aloud if TTS ON. Mic tap while speaking stops TTS immediately and starts listening.
- Errors always return to idle with a message, never leave the mic stuck: `noSpeech` ("Didn't catch that. Try again."), `networkRequired` (recognition needs a connection, offline: message plus text fallback), `unavailable`, `other` (generic). Messages shown through `AppToast` (polite) or an inline status line, not a dialog, except the rationale.
- Stop-speaking rules (all call `SpeechOutput.stop()`): user taps mic / starts listening; screen disposed or route popped; TTS toggle turned off; app goes to background (`AppLifecycleState.paused/inactive`). Listening is also cancelled on leaving the screen and on background (no audio capture while not in front).
- Only one of listening and speaking is ever active (no speaking into its own microphone).

## Assistant screen UI (follow `DESIGN_SYSTEM.md`, `.claude/skills/flutter/ui-system.md`)
- App bar: add a TTS toggle `IconButton` (volume_up_outlined / volume_off_outlined), 48dp, tooltip and semantics "Read replies aloud: on/off" with toggled state; change announced politely.
- Composer: text field stays. Voice sits in the same composer row: the Send button and mic share one slot (mic when the field is empty, Send when it has text), 48dp minimum. Alternative if that does not look right in the visual loop: a large mic button (>= 64dp) above the composer. Builder decides in the visual loop and records why in `build.md`. The request asks for a "big" mic: it must be visibly the primary voice affordance, at least 56dp.
- Mic states, each visually distinct without colour alone (icon plus label/shape change): idle (mic icon), requesting permission (busy), listening (stop icon, primary container pulsing ring), finalizing (busy), disabled while a reply is pending, unavailable. Each has a tooltip and semantics label ("Start voice input", "Stop listening", ...).
- Live transcript: while listening a transcript panel appears above the composer (not inside the list) showing partials with `bodyLarge`, wrapping up to ~4 lines then scrolling, with a placeholder "Listening..." before the first word. It is selectable false, cleared when listening ends. Long transcripts and 200% text must not overflow.
- Listening animation: a pulsing ring/scale driven by an `AnimationController`, using `AppMotion` tokens. When `AppMotion.reduced(context)` is true, no animation: a static ring plus the stop icon and the "Listening" text state.
- Semantics: on listening start announce "Listening" (live region); transcript panel is a polite live region but throttled (do not announce every partial; announce the final text once); errors are live regions; speaking state announced "Assistant is speaking" with the TTS toggle reachable to stop it. Mic and toggle are reachable in order.
- Stop speaking affordance: while speaking, the TTS toggle area (or a small stop control) can stop the current utterance without turning TTS off, if the visual loop shows the toggle alone is unclear (builder decides, documents).
- Layout: no overflow at 320dp wide and text scale 2.0, light and dark, with the soft keyboard open; targets >= 48dp; RTL-safe (`Directional` paddings).

## Platform config
Builder takes package names, versions, exact Android manifest entries (RECORD_AUDIO, `<queries>` for the speech recognition service intent if required) and iOS plist keys from `factory/005-voxa-voice/research/voice-packages.md`; if that file is missing, stop and ask the orchestrator, do not guess. Required outcomes:
- Android: `RECORD_AUDIO` and the Android 11+ package-visibility `<queries>` entry; INTERNET stays. `minSdk` meets the plugins' requirement (check the Flutter template value against the research file).
- iOS: `NSMicrophoneUsageDescription` and `NSSpeechRecognitionUsageDescription`, honest and specific, e.g. "Voxa uses the microphone to hear your spoken questions for the assistant." and "Voxa uses speech recognition to turn what you say into text. Depending on your device and language, audio may be sent to Apple to be transcribed." No audio background mode.
- Check each package per `ui-system.md` section 10 (last release date, maintenance, Flutter/Dart/AGP/Gradle compatibility with the pinned toolchain, a compile probe). Record the table in `build.md`. Run `flutter pub get` then `flutter build apk --debug` once; it must succeed.

## Privacy and store notes
- Transcripts and replies are user data: never logged, never in `debugPrint`, error reports (`error_reporting.dart`), analytics, exception messages, `toString()` of events or state, or toast/semantic debug output. Event and state classes override `toString` to omit text. The recognizer's own raw errors are mapped to enums, message strings dropped.
- Transcripts are not persisted except as the normal chat message after send; partial text is memory only and cleared on stop, cancel, error, dispose.
- Audio is never recorded or stored by Voxa.
- Add to README "Pending before release": platform speech services. Android SpeechRecognizer may be on-device or cloud (Google) depending on device and language; iOS SFSpeechRecognizer may send audio to Apple unless on-device is available and used; TTS is on-device with the system engine. Cover in the privacy policy, Play Data Safety (audio handled by the OS service, not collected by Voxa) and App Store privacy labels. Builder confirms behaviour from the research file and states what the app requests (for example whether on-device only is requested; default is not forced). Also update the README stage table row 5 only if the stage is complete.
- Store compliance review applies (permission rationale before prompt, honest usage strings, no background recording).

## Emulator
The emulator is shared with job 004. Do all non-device work first (code, unit/widget tests, `flutter analyze`, `flutter build apk --debug`). Capture screenshots only after the orchestrator says the emulator is free. A real mic on the emulator may not work: for the visual loop use a dev-only way to show the listening and transcript states (a debug fake `SpeechInput` selectable via the existing dev entry/flag pattern, isolated like 003's `dev/` code with the `dev_isolation_test` still passing) or the emulator's virtual microphone if it works. Evidence goes in `evidence/` with a README like 004.

## Acceptance criteria
1. Tapping the mic with no permission history shows the rationale; "Continue" triggers the OS prompt; "Not now" returns to idle with no prompt.
2. Granted: listening starts, partial text shows live, tapping again or a final result ends it; the final transcript is sent through `ChatViewModel.send` (one optimistic bubble, one request) and appears like a typed message. The text field still works and is unaffected.
3. Denied: message shown, mic usable again later. Permanently denied: message with "Open settings" that calls the settings opener. Unavailable recognizer: clear text-fallback message, no crash.
4. Blank/no speech, offline-needs-network, and unknown errors each return to idle with the specified message; mic never stuck.
5. With TTS on, a reply from a send in this session is spoken once; opening a conversation with history speaks nothing. With TTS off, nothing is spoken. The toggle persists across app restart (test: new container reads the stored value).
6. Speech stops on: mic tap, leaving the screen, toggle off, app backgrounded. Listening is cancelled on leave and background.
7. A very long final transcript is not silently truncated or sent over 4000 chars.
8. Mic and toggle have 48dp+ targets, tooltips, semantics; states distinguishable without colour; no overflow at 320dp wide with text 2.0, light and dark. Reduced motion gives a static listening indication.
9. No transcript or reply text appears in captured logs (see tests).
10. Android RECORD_AUDIO and queries entry, iOS two usage strings present; `flutter pub get`, `flutter analyze`, `flutter test` pass; `flutter build apk --debug` succeeds.
11. Visual loop (`visual-review.md` 3A) completed with real screenshots: light, dark, large text, for idle, requesting, listening with partial text, error/permission message, speaking, TTS off. reviewer-ui passes at >= 85. UI is not approved from Dart source alone.
12. No backend file changed; no AI/Gemini call or key in `mobile/`; `DESIGN_SYSTEM.md` unchanged (proposals only in `build.md`).

## Test strategy
- Unit (fakes, no plugins), `VoiceViewModel`: every transition above incl. each error and permission outcome; tap-while-finalizing ignored; mic disabled while `awaitingReply`; send called once with the final text; blank final does not send; stop rules (mic tap, dispose, toggle off, lifecycle paused) call `stop`/`cancel` on the fakes; no speech of history; only the reply from this session is spoken; TTS default ON, toggle persists (in-memory fake store plus one real `SharedPreferences.setMockInitialValues` test).
- Plugin adapters: map plugin result/error values to the enums (using the plugin's testable types where possible; otherwise a thin, documented untested shim, kept minimal).
- Widget (`assistant_screen_test` extended or `voice_controls_test`): every mic state renders its icon/tooltip/semantics; rationale dialog flow; permanently denied shows Open settings and calls the fake opener; live transcript appears and clears; TTS toggle icon/semantics and persistence; overflow matrix 320 and 1280 dp x text 1.0 and 2.0 x light and dark, with keyboard open; reduced motion (`MediaQuery.disableAnimations`) shows no running animation (`tester.hasRunningAnimations` false) and a static indicator; 48dp target checks.
- Log capture (pattern of `test/logging/app_log_capture_test.dart`): run a full voice send with sentinel transcript/reply strings, assert nothing in captured `debugPrint`/logger/error-report output contains the sentinels, with a negative control (a deliberately logging stub proves the capture would catch it). Include `toString()` of events and state.
- Manual/visual: items in criterion 11; on a real device if available, confirm real recognition and TTS once and record in `build.md`.

## Files expected to change or be added (mobile unless noted)
`pubspec.yaml`/`pubspec.lock`; `android/app/src/main/AndroidManifest.xml` (and `build.gradle*` only if `minSdk` requires); `ios/Runner/Info.plist`; domain `speech_input.dart`, `speech_output.dart`, settings opener; `data/.../speech_to_text_input.dart`, `flutter_tts_output.dart`, `tts_preference_store.dart`; `core/di/providers.dart`; `presentation/providers/voice_view_model.dart`; `presentation/screens/assistant_screen.dart` (app bar toggle, mic slot, transcript panel; split new widgets into `widgets/` or a `presentation/screens/voice/` file to keep the screen manageable); `core/theme/app_sizes.dart`; `test/helpers/` (fakes); new/extended tests above; `README.md` (Pending before release, voice section); `factory/005-voxa-voice/build.md`, `evidence/`. Untouched: `backend/`, `mobile/DESIGN_SYSTEM.md`, `factory/board.json`.

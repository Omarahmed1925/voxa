VERDICT: PASS

Scope: `git diff factory/004-voxa-chat...factory/005-voxa-voice` (mobile voice, manifest, plist, pubspec/lock, tests, evidence).

### Findings
No blocking issues. The areas checked:
- Transcript and reply text are never logged. `debugLogging` is left at its default (off) and `SpeechToTextInput` adds no logging. Plugin error strings are mapped to `SpeechErrorKind` and then dropped. The event `toString`s (`domain/voice/speech_input.dart`) and `VoiceState.toString` (`voice_view_model.dart:99`) leave out the text. `FlutterTtsOutput` swallows errors without logging them. No `debugPrint` was added in lib/data or lib/presentation for voice.
- The log-capture test (`test/logging/voice_log_capture_test.dart`) meets the knowledge/security.md rule:
  - It uses the real Dio stack with the debug logger on, including a 503 response that echoes the spoken words.
  - It asserts the logged paths actually ran (DioException, 503, state, event), so the test is not vacuous.
  - It logs `toString` and `ErrorReporting.describe` output.
  - Its negative control (`_LeakySpeechInput`) shows that the capture catches a leak.
- Permissions are minimal. The manifest adds only RECORD_AUDIO. It adds no BLUETOOTH* permission, and `androidNoBluetooth` is passed. `<queries>` adds only the RecognitionService and TTS_SERVICE intents. iOS adds only the two usage strings and no audio background mode.
- The dev voice demo cannot ship. `lib/dev/main_voice_demo.dart` throws under `kReleaseMode`. `dev_isolation_test` blocks any import of `dev/` from the app. No Gradle or Xcode config points at the demo entry.
- `SharedPrefsTtsPreferenceStore` writes one bool, `voice.readRepliesAloud`. Nothing else goes to shared_preferences.
- `openAppSettings` is called only from a user tap ("Open settings") after a permanent denial, behind the `AppSettingsOpener` interface.
- All dependencies are hosted on pub.dev with versions fixed in pubspec.lock. Publishers are verified (csdcorp.com, eyedeadevelopment.com, baseflow.com, flutter.dev). No git or path dependencies.
- No secrets, tokens or user text appear in build.md, evidence/README.md or visual/iter-1.md. The demo script uses invented text.

### Notes (LOW, non-blocking, follow-up)
**LOW: permission_handler 13.1.1 and its android/apple sub-packages were published the same day they were adopted (`mobile/pubspec.lock`).**
- Risk: a brand-new release has had no time for community scrutiny or a quick-follow fix.
- Fix: before release, re-check the changelog and advisories for 13.1.x, or pin 13.0.2 if a regression shows up.

**LOW: on iOS, flutter_tts forces CocoaPods, so permission_handler's `PERMISSION_MICROPHONE` and `PERMISSION_SPEECH_RECOGNIZER` macros may be required (research §3).**
- Without them, permissions are compiled out and report "denied". That fails closed, so it is not a leak.
- Fix: verify on the first iOS build, and add a Podfile with the macros if needed.

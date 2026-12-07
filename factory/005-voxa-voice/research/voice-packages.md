# Research: voice packages (STT + TTS + permissions) for 005-voxa-voice
All sources verified 2026-12-07. Project baseline: Flutter 3.50.2 / Dart 3.14.2, `sdk: ^3.14.0`; Android compileSdk 36, minSdk 24, targetSdk 36, AGP 9.3.1, Gradle 9.5.0, KGP 2.4.20, `gradle.properties` has `android.builtInKotlin=false` + `android.newDsl=false`; iOS deployment target 13.0 (pbxproj); **no `ios/Podfile`** (SwiftPM). Metadata comes from the pub.dev API (`https://pub.dev/api/packages/<name>`). Code facts come from the published archives (`https://pub.dev/api/archives/<name>-<ver>.tar.gz`).

## 1. speech_to_text — https://pub.dev/packages/speech_to_text
- **7.5.0**, published 2026-09-14, verified publisher csdcorp.com, 150 pub points, 1.63k likes. Requires `sdk: ^3.12.0`, `flutter: ">=3.44.0"`, so it is compatible. 7.6.0-beta.1–4 (last 2026-09-25) are prereleases; don't use them.
- Changelog 7.5.0: "Updates minimum supported SDK version to Flutter 3.44/Dart 3.12." and "Migrates to built-in Kotlin". Its `android/build.gradle` applies only `com.android.library` (no `kotlin-android`) and uses a `kotlin { compilerOptions {...} }` block. 7.2.0: "Updated to use Swift packages instead of pods" (`darwin/speech_to_text/Package.swift`: `.iOS("12.0")`).
- Android: plugin `minSdkVersion 21`, `compileSdk = flutter.compileSdkVersion`. README: "Version 5.2.0 of the plugin and later require at least `compileSdkVersion 31`". The plugin manifest declares no permissions, so the app must declare them.
- README manifest list: RECORD_AUDIO, INTERNET ("because speech recognition may use remote services"), BLUETOOTH, BLUETOOTH_ADMIN, BLUETOOTH_CONNECT. Also: "If you are targeting Android SDK ... 30 or later ... add" `<queries><intent><action android:name="android.speech.RecognitionService" /></intent></queries>`.
- Bluetooth: in the Kotlin source, `initialize` requests `RECORD_AUDIO` **plus `BLUETOOTH_CONNECT`** (a second "Nearby devices" prompt) unless `SpeechToText.androidNoBluetooth` is passed. Dartdoc for that option: "If your application does not need Bluetooth support on Android and you'd rather not have to ask for Bluetooth permission pass this option".
- iOS keys (README): `NSSpeechRecognitionUsageDescription` and `NSMicrophoneUsageDescription`. The README states no minimum iOS; Package.swift says 12.0, below our 13.0.
- **Permissions: the plugin requests them itself.** Dartdoc for `hasPermission`: "Returns true if the user has already granted permission ... does not prompt the user." It also says that if it returns false, "the [initialize] call will prompt the user". `initialize` returns false when denied ("False usually means that the user has denied permission"). On iOS it calls `SFSpeechRecognizer.requestAuthorization` then `requestRecordPermission`. If the status is already `.denied` or `.restricted` it returns false. **It cannot tell denied from permanently denied, and it cannot open Settings.**
- API: `initialize({onError, onStatus, debugLogging=false, finalTimeout=2s, options})`. Call it once per app: "Subsequent calls to `initialize` are ignored ... `onStatus` and `onError` callbacks cannot be reset", so keep a single instance.
  - Status values: `listening`, `notListening`, `done`.
  - `SpeechRecognitionError{errorMsg, permanent}`. Android strings include `error_permission`, `error_no_match`, `error_speech_timeout`, `error_network`, `error_busy`, `error_language_unavailable`.
  - `listen(onResult:, onSoundLevelChange:, listenOptions: SpeechListenOptions(partialResults: true (default), onDevice: false, listenMode: ListenMode.confirmation|dictation|search, cancelOnError: false, pauseFor, listenFor, localeId, autoPunctuation, enableHapticFeedback))`. The direct named args are `@Deprecated`.
  - `SpeechRecognitionResult.recognizedWords` + `.finalResult`. Also `stop()` (delivers a final result), `cancel()`, `isListening`, `isAvailable`, `locales()`.
- On-device: dartdoc says "If it cannot do this the listen attempt will fail".
  - iOS matches that: the source returns `onDeviceError` when `!supportsOnDeviceRecognition`.
  - **Android does not fail.** The source uses `createOnDeviceSpeechRecognizer` only when `isOnDeviceRecognitionAvailable`. Otherwise it falls back to `createSpeechRecognizer` (the default, possibly cloud recognizer) with `EXTRA_PREFER_OFFLINE`. On-device is therefore best-effort on Android.
- Known issues (README): "Android speech recognition has a very short timeout when the speaker pauses ... no way to change that behaviour". Android beeps on start/stop ("no supported way to disable it"). "Last word lost on Android". The iOS recognizer "resets the transcription after a pause" (7.1.0 workaround). The plugin is not for continuous listening.

## 2. flutter_tts — https://pub.dev/packages/flutter_tts
- **4.2.5**, published 2026-01-05 (11 months ago), verified publisher eyedeadevelopment.com, 150 points, 1.61k likes. Requires `sdk: ">=3.4.0 <4.0.0"`, `flutter: ">=1.22.0"`. 4.2.5: "Android: Fixing namespace path". 4.2.4: "Bump to AGP 8.13", "iOS: Add playbackAndRecord category".
- Android (archive `android/build.gradle`): `compileSdk 36`, `minSdkVersion 24`, which matches ours (the README still says 21). It **applies `kotlin-android`** (legacy KGP, `kotlin_version = '2.2.20'`), so it has not migrated to built-in Kotlin. README: "Apps targeting Android 11 that use text-to-speech should declare `TextToSpeech.Engine.INTENT_ACTION_TTS_SERVICE`" via `<queries><intent><action android:name="android.intent.action.TTS_SERVICE" /></intent></queries>`.
- iOS: **CocoaPods only** (`ios/flutter_tts.podspec`, no Package.swift). README: `setSharedInstance(true)` and `setIosAudioCategory(category, options, mode)`; the sample uses `ambient` + `allowBluetooth`/`allowBluetoothA2DP`/`mixWithOthers` + `voicePrompt`.
- API: `awaitSpeakCompletion(true)` makes `speak()` complete when speech ends. Also `stop()`, `getLanguages`, `setLanguage("en-US")`, `isLanguageAvailable`, `getVoices`, `setVoice({"name","locale"})`, and `setStart/Completion/Error/CancelHandler`. Android pause is emulated (SDK >= 26).

## 3. permission_handler — https://pub.dev/packages/permission_handler
- **13.1.1, published 2026-12-07 12:22Z (hours old)**, verified publisher baseflow.com, 160 points, 6.02k likes. Requires `sdk: ^3.12.0`, `flutter: ">=3.44.0"`. Pulls `permission_handler_android ^14.2.1` and `permission_handler_apple ^9.7.0`, both also published 2026-12-07. The previous stable release is 13.0.2 (2026-09-04, `sdk ^3.6.0`).
- 13.0.0 changelog: "**BREAKING CHANGE:** android compilesdk now set to version `compileSdkVersion 37`". The `permission_handler_android` module builds with `compileSdk = 37` and `minSdk = 24`; the README text still says 35. Our app stays at 36, so the plugin module needs SDK platform 37 installed. Confirm with the compile probe. The module also applies KGP (`kotlin-gradle-plugin:2.3.20`).
- iOS with SwiftPM: "Requires Flutter 3.44.0 or higher and Xcode 15.0". Permissions are compiled in automatically when the Info.plist key exists. "If no `Info.plist` is found, every permission is compiled out and all permission checks report `denied`." The Podfile macros (`PERMISSION_MICROPHONE=1`, `PERMISSION_SPEECH_RECOGNIZER=1` in `GCC_PREPROCESSOR_DEFINITIONS`) apply only on the CocoaPods path. Mapping: `Permission.microphone` → NSMicrophoneUsageDescription; `Permission.speech` → NSSpeechRecognitionUsageDescription.
- Permanently denied: "On Android, only the result of `request()` can be `permanentlyDenied`; `status` reports `denied` instead". Also: "Requesting a permanently denied permission is cheap, the OS resolves it immediately without showing a dialog." Use `(await Permission.microphone.request()).isPermanentlyDenied` → `openAppSettings()`. `shouldShowRequestRationale` is Android only. Statuses: granted/denied/restricted/permanentlyDenied/limited/provisional.

## 4. Platform permission guidance
- Android (https://developer.android.com/training/permissions/requesting):
  - "Ask for a permission in context, when the user starts to interact with the feature that requires it."
  - "Always provide the option to cancel an educational UI flow".
  - The rationale UI should include a "cancel" or "no thanks" button.
  - "if the user taps Deny ... more than once ... The user's action implies 'don't ask again'".
  - "Don't link to system settings in an effort to convince the user to change their decision". Nagging is discouraged.
  - Tip: "if microphone access is denied, you must still promote full usability of text functionality."
  - Android 11+ adds a one-time "Only this time" option for the microphone, so check permission on every use.
  - Testing: `adb shell pm clear-permission-flags PKG android.permission.RECORD_AUDIO user-set user-fixed`.
- Apple (doc JSON via `https://developer.apple.com/tutorials/data/documentation/...`, because the HTML pages render empty):
  - NSSpeechRecognitionUsageDescription page: "A message that tells people why the app is requesting to send user data to Apple's speech recognition servers." It also says: "If this key isn't present, your app crashes when it calls requestAuthorization(_:)". The key is required even when `requiresOnDeviceRecognition` is true.
  - "Asking permission to use speech recognition": "Do not request access ... if you do not intend to use the feature right away." Example strings include "The app uses speech recognition for dictating notes."
  - "Requesting access to protected resources": purpose string "typically in one complete sentence"; missing strings "might cause your app to crash".
- Google Play: the permissions/sensitive-APIs policy (https://support.google.com/googleplay/android-developer/answer/16558241) has no microphone-specific rule. It says "Request permissions ... to access data in context".

## 5. Privacy (for README "Pending before release" / Data safety)
- Android `SpeechRecognizer` reference: "The implementation of this API is likely to stream audio to remote servers to perform speech recognition. As such this API is not intended to be used for continuous recognition". `createOnDeviceSpeechRecognizer` / `isOnDeviceRecognitionAvailable` exist (the page marks both "Deprecated in API level 10000", meaning a future API level).
- Apple "Asking permission...": "capturing audio of the user's voice and sending that data to Apple's servers for processing ... you must make every effort to protect it." `requiresOnDeviceRecognition`: "prevent ... from sending audio over the network. However, on-device requests won't be as accurate"; it is only honored if `supportsOnDeviceRecognition`. SFSpeechRecognizer limits: per-device and per-app daily limits, and a "one-minute limit on audio duration". Also: "Don't send passwords, health or financial data".
- Play Data safety (answer/10787469): "Voice or sound recordings" is an audio data type. "Collection" means transmitting off device, including "by libraries and/or SDKs used in your app". The page does not address audio streamed by an OS speech service, so the owner needs to decide. Transcripts sent to the Voxa backend are already "collected" as messages.
- TTS: no source found stating where flutter_tts or platform engines synthesize; don't claim it in the privacy policy without a source.

## 6. Testing
- Flutter (https://docs.flutter.dev/testing/plugins-in-tests): "the best approach is to wrap plugin calls in your own API, and provide a way of mocking your own API in tests". Mocking the platform interface or using `TestDefaultBinaryMessenger` is a fallback. This matches `SpeechInput`/`SpeechOutput` with fakes.
- Android emulator (https://developer.android.com/studio/run/emulator-extended-controls): "microphone input is disabled by default ... turn on **Enable Host Microphone Access**". The STT README notes that emulators may fail with Error 9 until the Google app is enabled and has mic permission.
- iOS Simulator (README): download a voice under Accessibility > Spoken content > Voices. A Bluetooth headset on the Mac can break recognition.

## Gaps vs knowledge base
- `store-*.md` and `security.md` have no rule on speech/mic, Info.plist key crash risk, or vendor-server audio. ui-system.md §10 lists no audio packages.
- Retro 002 (#7) applies: run `flutter pub get` before the debug APK build.

## Recommendation
- pubspec: `speech_to_text: ^7.5.0`, `flutter_tts: ^4.2.5`, `permission_handler: ^13.1.1`.
  - Alternatively pin `13.0.2` if the probe fails; 13.1.1 is hours old.
  - If speech_to_text 7.5.0 fails under `builtInKotlin=false` (see first pitfall), fall back to **7.4.0** (2026-05-19, applies `kotlin-android`, `sdk >=3.3.0`).
- Use permission_handler for the flow: rationale → `request()` → `isPermanentlyDenied` → `openAppSettings()`. Request mic (+ `Permission.speech` on iOS) before calling `stt.initialize(options: [SpeechToText.androidNoBluetooth])`, so the plugin's own prompt never fires.
- AndroidManifest (INTERNET already present; omit BLUETOOTH* since `androidNoBluetooth` is used):
  `<uses-permission android:name="android.permission.RECORD_AUDIO"/>`
  and add inside the existing `<queries>`: `<intent><action android:name="android.speech.RecognitionService" /></intent>` and `<intent><action android:name="android.intent.action.TTS_SERVICE" /></intent>`
- Info.plist (honest, one sentence each):
  `<key>NSMicrophoneUsageDescription</key><string>Voxa uses the microphone only while you hold or tap the mic button, to turn what you say into a message.</string>`
  `<key>NSSpeechRecognitionUsageDescription</key><string>Voxa sends your voice to Apple's speech recognition to turn it into text, which is then sent as your message to the Voxa assistant.</string>`
- Pitfalls:
  1. **Kotlin mix.** speech_to_text 7.5.0 relies on built-in Kotlin, while the app has `builtInKotlin=false` and flutter_tts/permission_handler_android apply KGP. Flutter's migration page gives no guidance for mixing. Run `flutter pub get` + `flutter build apk --debug` first and check `SpeechToTextPlugin` compiles.
  2. permission_handler_android compiles with SDK 37.
  3. flutter_tts is CocoaPods-only, so iOS falls back to CocoaPods despite SwiftPM. Flutter docs: CocoaPods registry "read-only on December 2, 2026".
  4. Android `onDevice` silently falls back to the default recognizer.
  5. Call `tts.stop()` before `stt.listen()`. On iOS both plugins set the AVAudioSession category (STT uses `playAndRecord` and restores the previous category on stop).
  6. Short Android pause timeout, and iOS's one-minute limit: treat `done`/`notListening` as end of utterance.
  7. Never log `recognizedWords`. Keep `debugLogging: false`.

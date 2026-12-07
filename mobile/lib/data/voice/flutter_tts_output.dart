import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:voxa/domain/voice/speech_output.dart';

/// [SpeechOutput] on the system text-to-speech engine (flutter_tts).
/// `speak` waits for the end of the utterance (`awaitSpeakCompletion`).
/// Failures are swallowed: a reply that cannot be read aloud is still on
/// screen. The text is never logged (the plugin logs utterance ids only).
class FlutterTtsOutput implements SpeechOutput {
  FlutterTtsOutput({FlutterTts? tts, TargetPlatform? platform})
    : _tts = tts ?? FlutterTts(),
      _platform = platform ?? defaultTargetPlatform;

  final FlutterTts _tts;
  final TargetPlatform _platform;
  bool _configured = false;

  Future<void> _configure() async {
    if (_configured) return;
    await _tts.awaitSpeakCompletion(true);
    if (_platform == TargetPlatform.iOS) {
      // Unverified on a device (no macOS host): play through the speaker
      // even with the silent switch on, ducking other audio.
      await _tts.setSharedInstance(true);
      await _tts.setIosAudioCategory(IosTextToSpeechAudioCategory.playback, [
        IosTextToSpeechAudioCategoryOptions.duckOthers,
      ], IosTextToSpeechAudioMode.voicePrompt);
    }
    _configured = true;
  }

  @override
  Future<bool> get isAvailable async {
    if (_platform != TargetPlatform.android) return true;
    try {
      final engines = await _tts.getEngines;
      return engines is List && engines.isNotEmpty;
    } on Exception {
      return false;
    }
  }

  @override
  Future<void> speak(String text) async {
    try {
      await _configure();
      await _tts.speak(text);
    } on Exception {
      // Not critical: the reply stays readable on screen.
    }
  }

  @override
  Future<void> stop() async {
    try {
      await _tts.stop();
    } on Exception {
      // Already silent.
    }
  }
}

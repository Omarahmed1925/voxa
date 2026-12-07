/// Text-to-speech behind an interface (the plugin lives in the data layer).
abstract interface class SpeechOutput {
  /// Whether the device has a speech engine.
  Future<bool> get isAvailable;

  /// Speaks [text]. Completes when speech ends, is stopped, or fails; never
  /// throws.
  Future<void> speak(String text);

  /// Stops speaking now. Safe to call when silent.
  Future<void> stop();
}

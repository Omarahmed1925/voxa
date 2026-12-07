/// The per-device "read replies aloud" preference. Not secret, not per user.
abstract interface class TtsPreferenceStore {
  /// The stored value, or [defaultEnabled] when never set.
  Future<bool> read();

  Future<void> write(bool enabled);

  static const bool defaultEnabled = true;
}

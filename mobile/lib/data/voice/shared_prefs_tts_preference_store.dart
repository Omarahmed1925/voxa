import 'package:shared_preferences/shared_preferences.dart';
import 'package:voxa/domain/voice/tts_preference_store.dart';

/// The "read replies aloud" switch in plain shared preferences: a
/// non-secret per-device bool, so not secure storage.
class SharedPrefsTtsPreferenceStore implements TtsPreferenceStore {
  const SharedPrefsTtsPreferenceStore();

  static const String key = 'voice.readRepliesAloud';

  @override
  Future<bool> read() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      return prefs.getBool(key) ?? TtsPreferenceStore.defaultEnabled;
    } on Exception {
      return TtsPreferenceStore.defaultEnabled;
    }
  }

  @override
  Future<void> write(bool enabled) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool(key, enabled);
  }

  @override
  Future<void> clear() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(key);
  }
}

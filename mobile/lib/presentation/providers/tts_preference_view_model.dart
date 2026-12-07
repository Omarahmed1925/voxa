import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/domain/voice/tts_preference_store.dart';

/// "Read replies aloud", per device, default on. Kept for the app run; the
/// stored value is read once and written on every change.
class TtsPreferenceViewModel extends AsyncNotifier<bool> {
  @override
  Future<bool> build() => ref.read(ttsPreferenceStoreProvider).read();

  /// The value to act on now: the default until the stored one is read.
  bool get enabled => state.value ?? TtsPreferenceStore.defaultEnabled;

  Future<void> setEnabled(bool enabled) async {
    state = AsyncData(enabled);
    try {
      await ref.read(ttsPreferenceStoreProvider).write(enabled);
    } on Exception {
      // Still applied for this run; it just won't survive a restart.
    }
  }
}

final ttsPreferenceProvider =
    AsyncNotifierProvider<TtsPreferenceViewModel, bool>(
      TtsPreferenceViewModel.new,
    );

/// Convenience for widgets: the current value (default while loading).
bool readRepliesAloud(WidgetRef ref) =>
    ref.watch(ttsPreferenceProvider).value ?? TtsPreferenceStore.defaultEnabled;

/// Toggles the preference (fire and forget from a button).
void toggleReadRepliesAloud(WidgetRef ref) {
  final notifier = ref.read(ttsPreferenceProvider.notifier);
  unawaited(notifier.setEnabled(!notifier.enabled));
}

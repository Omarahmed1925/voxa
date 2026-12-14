import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';

/// The version of the consent text the app shows (server
/// `AiConsentService.CURRENT_VERSION`). Raise both when the text changes
/// materially, so every user is asked again.
const int aiConsentVersion = 1;

/// The AI consent screen's "Agree". On success the signed-in user carries
/// `aiConsent: true` and the chats open; any failure keeps the screen with a
/// retry.
class AiConsentViewModel extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  /// `true` once the server recorded the agreement.
  Future<bool> agree() async {
    if (state.isLoading) return false; // double-tap guard
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => ref.read(agreeToAiUseCaseProvider).invoke(aiConsentVersion),
    );
    if (!ref.mounted) return result.hasValue;
    if (result case AsyncData(:final value)) {
      state = const AsyncData(null);
      ref.read(authStateProvider.notifier).setAuthenticated(value);
      return value.aiConsent;
    }
    state = AsyncError(result.error!, result.stackTrace ?? StackTrace.empty);
    return false;
  }
}

final aiConsentViewModelProvider =
    NotifierProvider.autoDispose<AiConsentViewModel, AsyncValue<void>>(
      AiConsentViewModel.new,
    );

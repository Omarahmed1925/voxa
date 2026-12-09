import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';

/// The Delete account dialog's submission. Loading and errors live here; on
/// success the device forgets the account ([AuthStateNotifier.accountDeleted])
/// and the router takes the user to Login. Any failure keeps the session.
class DeleteAccountViewModel extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  /// `true` once the account is deleted.
  Future<bool> submit(String password) async {
    if (state.isLoading) return false; // double-tap guard
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => ref.read(deleteAccountUseCaseProvider).invoke(password),
    );
    if (!ref.mounted) return !result.hasError;
    if (result.hasError) {
      state = result;
      return false;
    }
    state = const AsyncData(null);
    await ref.read(authStateProvider.notifier).accountDeleted();
    return true;
  }

  /// The user edited the password: the last server error no longer applies.
  void clearError() {
    if (state.hasError) state = const AsyncData(null);
  }
}

final deleteAccountViewModelProvider =
    NotifierProvider.autoDispose<DeleteAccountViewModel, AsyncValue<void>>(
      DeleteAccountViewModel.new,
    );

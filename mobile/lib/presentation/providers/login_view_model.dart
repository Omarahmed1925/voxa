import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';

/// Login form submission. Loading/error live here; success updates the
/// app-wide auth state, and the router takes the user Home.
class LoginViewModel extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<void> submit({required String email, required String password}) async {
    if (state.isLoading) return; // double-tap guard
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => ref
          .read(loginUseCaseProvider)
          .invoke(LoginRequest(email: email, password: password)),
    );
    if (!ref.mounted) return;
    state = result.whenData((_) {});
    if (result case AsyncData(:final value)) {
      ref.read(authStateProvider.notifier).setAuthenticated(value);
    }
  }
}

final loginViewModelProvider =
    NotifierProvider.autoDispose<LoginViewModel, AsyncValue<void>>(
      LoginViewModel.new,
    );

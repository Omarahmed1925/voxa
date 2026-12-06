import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/domain/models/register_request.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';

/// Registration form submission; same flow as [LoginViewModel].
class RegisterViewModel extends Notifier<AsyncValue<void>> {
  @override
  AsyncValue<void> build() => const AsyncData(null);

  Future<void> submit({
    required String displayName,
    required String email,
    required String password,
  }) async {
    if (state.isLoading) return; // double-tap guard
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () => ref
          .read(registerUseCaseProvider)
          .invoke(
            RegisterRequest(
              email: email,
              password: password,
              displayName: displayName,
            ),
          ),
    );
    if (!ref.mounted) return;
    state = result.whenData((_) {});
    if (result case AsyncData(:final value)) {
      ref.read(authStateProvider.notifier).setAuthenticated(value);
    }
  }
}

final registerViewModelProvider =
    NotifierProvider.autoDispose<RegisterViewModel, AsyncValue<void>>(
      RegisterViewModel.new,
    );

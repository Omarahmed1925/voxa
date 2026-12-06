import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';

/// Start-up check: backend reachable, then restore the stored session.
/// On success it only sets the auth state; the router moves on from there.
class SplashViewModel extends AsyncNotifier<void> {
  @override
  Future<void> build() async {
    // Same guard as retry(): any error type, not only AppException, becomes
    // an AsyncError, so the screen can never stay on the spinner.
    final result = await AsyncValue.guard(_restoreSession);
    if (result case AsyncError(:final error, :final stackTrace)) {
      Error.throwWithStackTrace(error, stackTrace);
    }
  }

  Future<void> retry() async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(_restoreSession);
    if (ref.mounted) state = result;
  }

  Future<void> _restoreSession() async {
    await ref.read(checkBackendHealthUseCaseProvider).invoke();
    if (!ref.mounted) return;
    final hasSession = await ref.read(hasStoredSessionUseCaseProvider).invoke();
    if (!ref.mounted) return;
    final auth = ref.read(authStateProvider.notifier);
    if (!hasSession) {
      auth.setUnauthenticated();
      return;
    }
    try {
      // An expired access token is refreshed silently by the interceptor.
      auth.setAuthenticated(
        await ref.read(getCurrentUserUseCaseProvider).invoke(),
      );
    } on ServerException catch (e) {
      if (e.statusCode != 401) rethrow;
      // The 401 survived the interceptor: it already cleared the tokens and
      // reported "session ended" (which shows the banner on Login). Network
      // and server errors are rethrown above and keep the tokens.
      if (ref.mounted && ref.read(authStateProvider) is AuthUnknown) {
        auth.setUnauthenticated();
      }
    }
  }
}

final splashViewModelProvider = AsyncNotifierProvider<SplashViewModel, void>(
  SplashViewModel.new,
  // Riverpod 3 retries failed providers automatically by default. The splash
  // error must stay on screen until the user taps Retry, so auto-retry is off.
  retry: (_, _) => null,
);

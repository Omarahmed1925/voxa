import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/backend_health.dart';

/// Checks the backend on start and on user-driven retry.
class SplashViewModel extends AsyncNotifier<BackendHealth> {
  @override
  FutureOr<BackendHealth> build() => _check();

  Future<void> retry() async {
    state = const AsyncLoading();
    try {
      final health = await _check();
      if (ref.mounted) state = AsyncData(health);
    } on AppException catch (e, stackTrace) {
      if (ref.mounted) state = AsyncError(e, stackTrace);
    }
  }

  Future<BackendHealth> _check() =>
      ref.read(checkBackendHealthUseCaseProvider).invoke();
}

final splashViewModelProvider =
    AsyncNotifierProvider<SplashViewModel, BackendHealth>(
      SplashViewModel.new,
      // Riverpod 3 retries failed providers automatically by default. The splash
      // error must stay on screen until the user taps Retry, so auto-retry is off.
      retry: (_, _) => null,
    );

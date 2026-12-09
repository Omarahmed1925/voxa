import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';

/// Today's usage and the server's flags (`GET /me/usage`): the one source of
/// both, read after login. Signed out: [Usage.none]. Read again after every
/// counted action (a reply or image finished, failed or replayed) and when
/// the Profile opens, so the counts stay true. A refresh keeps the last value
/// on screen while it loads.
class UsageViewModel extends AsyncNotifier<Usage> {
  @override
  Future<Usage> build() async {
    // A new session (or a logout) reads again.
    final signedIn = ref.watch(
      authStateProvider.select((auth) => auth is Authenticated),
    );
    if (!signedIn) return Usage.none;
    return ref.read(getUsageUseCaseProvider).invoke();
  }

  /// Reads again. Concurrent calls share one request.
  Future<void> refresh() {
    final running = _running;
    if (running != null) return running;
    final next = _read();
    _running = next;
    return next.whenComplete(() => _running = null);
  }

  Future<void>? _running;

  Future<void> _read() async {
    final signedIn = ref.read(authStateProvider) is Authenticated;
    if (!signedIn) {
      state = const AsyncData(Usage.none);
      return;
    }
    // The previous value stays readable while loading.
    state = const AsyncLoading<Usage>();
    final next = await AsyncValue.guard(
      () => ref.read(getUsageUseCaseProvider).invoke(),
    );
    if (ref.mounted) state = next;
  }

  /// After a counted action: fire and forget; a failed read keeps the
  /// previous counts' error state for the Profile to retry.
  void countedActionFinished() => unawaited(refresh());
}

/// No automatic retry: a failed read is retried by the Profile's Retry, pull
/// to refresh, the next counted action, or the Gallery opening.
final usageProvider = AsyncNotifierProvider<UsageViewModel, Usage>(
  UsageViewModel.new,
  retry: (_, _) => null,
);

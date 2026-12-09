import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/domain/models/feature_flags.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';

/// The server's feature flags (`GET /me/usage`), read once per session after
/// login. Signed out, loading or failed: [FeatureFlags.off] for every reader
/// (fail closed). A failed read is retried on the next app start or when the
/// Gallery opens ([ensureLoaded]); a 503 IMAGE_GENERATION_DISABLED calls
/// [refresh]. A flag change on the server needs no app update.
class FeatureFlagsViewModel extends AsyncNotifier<FeatureFlags> {
  @override
  Future<FeatureFlags> build() async {
    // A new session (or a logout) reads again.
    final signedIn = ref.watch(
      authStateProvider.select((auth) => auth is Authenticated),
    );
    if (!signedIn) return FeatureFlags.off;
    return ref.read(getFeatureFlagsUseCaseProvider).invoke();
  }

  /// Reads the flags again (e.g. after the server said images are off).
  Future<void> refresh() async {
    state = const AsyncLoading<FeatureFlags>();
    final next = await AsyncValue.guard(
      () => ref.read(getFeatureFlagsUseCaseProvider).invoke(),
    );
    if (ref.mounted) state = next;
  }

  /// Reads again only when the last read failed.
  Future<void> ensureLoaded() async {
    if (state.hasError && !state.isLoading) await refresh();
  }
}

/// No automatic retry: a failed read stays off until the next app start or
/// Gallery open (AC21), instead of polling the server.
final featureFlagsProvider =
    AsyncNotifierProvider<FeatureFlagsViewModel, FeatureFlags>(
      FeatureFlagsViewModel.new,
      retry: (_, _) => null,
    );

/// Whether image actions show. False while the flags load (also a re-read,
/// e.g. after logout or a 503 DISABLED) or after an error.
final imageGenerationEnabledProvider = Provider<bool>((ref) {
  final flags = ref.watch(featureFlagsProvider);
  if (flags.hasError || flags.isLoading) return false;
  return flags.value?.imageGenerationEnabled ?? false;
});

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/domain/models/feature_flags.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';

/// The server's feature flags, derived from [usageProvider] (one request
/// source, no second fetch). Signed out, loading or failed: off for every
/// reader (fail closed). A routine usage re-read after a reply does not
/// flicker the flags: they change only when a read finishes. A failed read is
/// retried on the next app start or when the Gallery opens ([ensureLoaded]);
/// a 503 IMAGE_GENERATION_DISABLED calls [refresh]. A flag change on the
/// server needs no app update.
class FeatureFlagsViewModel extends AsyncNotifier<FeatureFlags> {
  @override
  Future<FeatureFlags> build() async {
    // Signed out: off at once (fail closed); a new session reads again.
    final signedIn = ref.watch(
      authStateProvider.select((auth) => auth is Authenticated),
    );
    if (!signedIn) return FeatureFlags.off;
    ref.listen<AsyncValue<Usage>>(usageProvider, (_, next) {
      if (next.isLoading) return;
      // A failed re-read keeps the last known flags; only a first read that
      // failed turns them off.
      final usage = next.value;
      if (usage != null) {
        state = AsyncData(usage.flags);
      } else if (next.hasError) {
        state = AsyncError<FeatureFlags>(next.error!, next.stackTrace!);
      }
    });
    return (await ref.read(usageProvider.future)).flags;
  }

  /// Reads again (e.g. after the server said images are off). The flags read
  /// as loading, so image actions hide until the answer arrives.
  Future<void> refresh() async {
    state = const AsyncLoading<FeatureFlags>();
    await ref.read(usageProvider.notifier).refresh();
    if (!ref.mounted) return;
    final usage = ref.read(usageProvider);
    // An explicit re-read (503 DISABLED, Gallery open) trusts only a fresh
    // answer: a failure leaves the flags off.
    state = usage.hasError
        ? AsyncError<FeatureFlags>(usage.error!, usage.stackTrace!)
        : AsyncData(usage.value?.flags ?? FeatureFlags.off);
  }

  /// Reads again only when the last read failed.
  Future<void> ensureLoaded() async {
    if (state.hasError && !state.isLoading) await refresh();
  }
}

/// No automatic retry: a failed read stays off until the next app start or
/// Gallery open (spec 007 AC21), instead of polling the server.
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

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/backend_health.dart';
import 'package:voxa/presentation/providers/splash_view_model.dart';

/// Temporary stage-1 start screen: proves the app can reach the backend.
/// Stage 2 replaces its routing logic with the token check.
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  static const String appName = 'Voxa';

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final healthState = ref.watch(splashViewModelProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(_Spacing.screen),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(appName, style: textTheme.displayMedium),
                const SizedBox(height: _Spacing.section),
                // Loading is shown on every (re)check, including Retry after an error.
                healthState.when(
                  skipLoadingOnRefresh: false,
                  skipLoadingOnReload: false,
                  loading: () => const _ConnectingView(),
                  data: (health) => _ConnectedView(health: health),
                  error: (error, _) => _ErrorView(
                    message: _userMessage(error),
                    onRetry: () =>
                        ref.read(splashViewModelProvider.notifier).retry(),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Only [AppException] messages are written for users; anything else gets a generic text.
  static String _userMessage(Object error) => error is AppException
      ? error.message
      : 'Something went wrong. Please try again.';
}

class _Spacing {
  const _Spacing._();

  static const double screen = 24;
  static const double section = 32;
  static const double item = 16;
}

class _ConnectingView extends StatelessWidget {
  const _ConnectingView();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: _Spacing.item),
        Text('Connecting…', style: Theme.of(context).textTheme.bodyLarge),
      ],
    );
  }
}

class _ConnectedView extends StatelessWidget {
  const _ConnectedView({required this.health});

  final BackendHealth health;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.check_circle, color: theme.colorScheme.primary),
        const SizedBox(height: _Spacing.item),
        Text(
          'Backend connected · v${health.version}',
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
      ],
    );
  }
}

class _ErrorView extends StatelessWidget {
  const _ErrorView({required this.message, required this.onRetry});

  final String message;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Icon(Icons.cloud_off, color: theme.colorScheme.error),
        const SizedBox(height: _Spacing.item),
        Text(
          "Can't reach the backend",
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: _Spacing.item),
        Text(
          message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: _Spacing.section),
        FilledButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/presentation/providers/splash_view_model.dart';

/// Start screen: checks the backend, then restores the stored session. The
/// router leaves this screen as soon as the auth state is known; it only
/// stays when the check fails (error + Retry).
class SplashScreen extends ConsumerWidget {
  const SplashScreen({super.key});

  /// Title of the error view, for any failure (network, server, unexpected).
  static const String errorTitle = "Couldn't connect to ${AppConfig.appName}";

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final startState = ref.watch(splashViewModelProvider);
    final textTheme = Theme.of(context).textTheme;

    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.screen),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(AppConfig.appName, style: textTheme.displayMedium),
                const SizedBox(height: AppSpacing.section),
                // Loading is shown on every (re)check, including Retry after an error.
                startState.when(
                  skipLoadingOnRefresh: false,
                  skipLoadingOnReload: false,
                  loading: () => const _ConnectingView(),
                  // Done: the router is about to move on.
                  data: (_) => const _ConnectingView(),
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
  static String _userMessage(Object error) =>
      error is AppException ? error.message : ApiErrorCodes.genericMessage;
}

class _ConnectingView extends StatelessWidget {
  const _ConnectingView();

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        const CircularProgressIndicator(),
        const SizedBox(height: AppSpacing.item),
        Text('Connecting…', style: Theme.of(context).textTheme.bodyLarge),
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
        const SizedBox(height: AppSpacing.item),
        Text(
          SplashScreen.errorTitle,
          style: theme.textTheme.titleMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.item),
        Text(
          message,
          style: theme.textTheme.bodyMedium?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.section),
        FilledButton(onPressed: onRetry, child: const Text('Retry')),
      ],
    );
  }
}

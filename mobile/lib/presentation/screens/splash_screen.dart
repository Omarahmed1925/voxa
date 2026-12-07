import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/presentation/providers/splash_view_model.dart';
import 'package:voxa/widgets/state_view.dart';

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
                  // The same error state as the rest of the app.
                  error: (error, _) => StateView.error(
                    title: errorTitle,
                    message: _userMessage(error),
                    onAction: () =>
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

  /// Body under [errorTitle] when the server can't be reached; it does not
  /// repeat the title.
  static const String networkMessage = 'Check your connection and try again.';

  /// Only [AppException] messages are written for users; anything else gets a generic text.
  static String _userMessage(Object error) => switch (error) {
    NetworkException() => networkMessage,
    AppException(:final message) => message,
    _ => ApiErrorCodes.genericMessage,
  };
}

class _ConnectingView extends StatelessWidget {
  const _ConnectingView();

  @override
  Widget build(BuildContext context) {
    final color = Theme.of(context).colorScheme.primary;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        // The shared spinner style (with its faint track), at state-icon size.
        SizedBox.square(
          dimension: AppSizes.stateIcon,
          child: CircularProgressIndicator(
            strokeWidth: AppSizes.spinnerStroke,
            color: color,
            backgroundColor: color.withValues(
              alpha: color.a * AppSizes.spinnerTrackOpacity,
            ),
          ),
        ),
        const SizedBox(height: AppSpacing.item),
        Text('Connecting…', style: Theme.of(context).textTheme.bodyLarge),
      ],
    );
  }
}

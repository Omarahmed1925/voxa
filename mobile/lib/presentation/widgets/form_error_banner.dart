import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_spacing.dart';

/// A form-level message above the fields: errors that belong to no single
/// field (wrong credentials, network) or a notice (session ended). Announced
/// by screen readers when it appears.
class FormErrorBanner extends StatelessWidget {
  const FormErrorBanner({
    super.key,
    required this.message,
    this.isError = true,
  });

  final String message;

  /// `false` renders an informational notice instead of an error.
  final bool isError;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final background = isError
        ? scheme.errorContainer
        : scheme.secondaryContainer;
    final foreground = isError
        ? scheme.onErrorContainer
        : scheme.onSecondaryContainer;
    return Semantics(
      liveRegion: true,
      container: true,
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: background,
          borderRadius: BorderRadius.circular(AppSpacing.cornerRadius),
        ),
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.inner),
          child: Row(
            children: [
              Icon(
                isError ? Icons.error_outline : Icons.info_outline,
                color: foreground,
              ),
              const SizedBox(width: AppSpacing.inner),
              Expanded(
                child: Text(
                  message,
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: foreground,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

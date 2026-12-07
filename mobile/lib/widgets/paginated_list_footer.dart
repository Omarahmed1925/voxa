import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_list_row.dart';

/// What the end of a paginated list shows (ui-system.md §4A).
enum FooterStatus {
  /// More pages may exist; nothing is loading.
  idle,

  /// The next page is loading: skeleton rows where the rows will appear.
  loading,

  /// The next page failed: rows stay, one line + Retry, auto-loading paused.
  error,

  /// No more pages.
  end,
}

/// The last item of a paginated list.
class PaginatedListFooter extends StatelessWidget {
  const PaginatedListFooter({
    super.key,
    required this.status,
    required this.onRetry,
    this.errorMessage = defaultErrorMessage,
    this.loadingLabel = 'Loading more',
    this.endLabel,
  });

  static const String defaultErrorMessage = "Couldn't load more";

  final FooterStatus status;
  final VoidCallback onRetry;
  final String errorMessage;
  final String loadingLabel;

  /// A quiet end marker; `null` shows nothing at the end.
  final String? endLabel;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    switch (status) {
      case FooterStatus.idle:
        return const SizedBox.shrink();
      case FooterStatus.loading:
        return AppListRowSkeleton(
          count: AppSizes.footerSkeletonRows,
          semanticsLabel: loadingLabel,
        );
      case FooterStatus.error:
        return Padding(
          padding: const EdgeInsetsDirectional.only(
            start: AppSpacing.lg,
            end: AppSpacing.sm,
            top: AppSpacing.sm,
            bottom: AppSpacing.sm,
          ),
          // Side by side when it fits; stacked at large text.
          child: OverflowBar(
            alignment: MainAxisAlignment.spaceBetween,
            overflowAlignment: OverflowBarAlignment.start,
            overflowSpacing: AppSpacing.xs,
            children: [
              Semantics(
                liveRegion: true,
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                  child: Text(
                    errorMessage,
                    style: theme.textTheme.bodyMedium?.copyWith(color: muted),
                  ),
                ),
              ),
              AppButton.tertiary(
                label: 'Retry',
                icon: Icons.refresh_outlined,
                onPressed: onRetry,
              ),
            ],
          ),
        );
      case FooterStatus.end:
        final endLabel = this.endLabel;
        if (endLabel == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.xl,
          ),
          child: Text(
            endLabel,
            textAlign: TextAlign.center,
            style: theme.textTheme.labelMedium?.copyWith(color: muted),
          ),
        );
    }
  }
}

import 'package:flutter/semantics.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/widgets/app_skeleton.dart';

/// A typography-led list row (DESIGN_SYSTEM.md, Lists): one-line title and a
/// muted trailing [meta] (e.g. a relative date). No card, border or per-row
/// icon; rows are separated by spacing. At large text the meta stacks under
/// the title instead of squeezing it.
class AppListRow extends StatelessWidget {
  const AppListRow({
    super.key,
    required this.title,
    this.meta,
    this.trailing,
    this.onTap,
    this.onLongPress,
    this.semanticActions,
  });

  /// Text scale from which the meta moves under the title.
  static const double stackedTextScale = 1.3;

  final String title;
  final String? meta;

  /// An optional trailing control, e.g. a "More options" icon button.
  final Widget? trailing;
  final VoidCallback? onTap;
  final VoidCallback? onLongPress;

  /// Screen-reader actions (rename, delete) so no gesture is required.
  final Map<CustomSemanticsAction, VoidCallback>? semanticActions;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final meta = this.meta;
    final trailing = this.trailing;
    final stacked =
        MediaQuery.textScalerOf(context).scale(1) >= stackedTextScale;
    final titleText = Text(
      title,
      maxLines: stacked ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: theme.textTheme.titleMedium,
    );
    final metaText = meta == null
        ? null
        : Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.labelMedium?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          );

    final Widget text = stacked
        ? Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            mainAxisSize: MainAxisSize.min,
            children: [
              titleText,
              if (metaText != null) ...[
                const SizedBox(height: AppSpacing.xs),
                metaText,
              ],
            ],
          )
        : Row(
            children: [
              Expanded(child: titleText),
              if (metaText != null) ...[
                const SizedBox(width: AppSpacing.md),
                metaText,
              ],
            ],
          );

    return Semantics(
      customSemanticsActions: semanticActions,
      child: InkWell(
        onTap: onTap,
        onLongPress: onLongPress,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: AppSizes.rowMinHeight),
          child: Padding(
            // With a 48dp trailing control the row is 56dp, as without one.
            padding: EdgeInsetsDirectional.only(
              start: AppSpacing.lg,
              end: trailing == null ? AppSpacing.lg : AppSpacing.xs,
              top: trailing == null ? AppSpacing.md : AppSpacing.xs,
              bottom: trailing == null ? AppSpacing.md : AppSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(child: text),
                if (trailing != null) ...[
                  const SizedBox(width: AppSpacing.xs),
                  trailing,
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Placeholder rows with the exact anatomy of [AppListRow].
class AppListRowSkeleton extends StatelessWidget {
  const AppListRowSkeleton({
    super.key,
    this.count = 1,
    this.semanticsLabel = 'Loading',
    this.withTrailing = true,
  });

  static const String _longTitle = 'Placeholder conversation title';
  static const String _shortTitle = 'Shorter placeholder';
  static const String _meta = 'Yesterday';

  final int count;
  final String semanticsLabel;

  /// Reserve the trailing control's space, so the meta lines up with real
  /// rows that have a "More options" button.
  final bool withTrailing;

  @override
  Widget build(BuildContext context) {
    return AppSkeleton(
      semanticsLabel: semanticsLabel,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          for (var i = 0; i < count; i++)
            AppListRow(
              // Never visible: only the shape of the text is painted.
              // Varied lengths read as real titles rather than a grid.
              title: i.isEven ? _longTitle : _shortTitle,
              meta: _meta,
              trailing: withTrailing
                  ? const SizedBox.square(dimension: AppSizes.minTouchTarget)
                  : null,
            ),
        ],
      ),
    );
  }
}

/// A quiet group header (e.g. "Today", "Previous 7 days"): small,
/// sentence case, muted. Never an all-caps eyebrow.
class AppSectionHeader extends StatelessWidget {
  const AppSectionHeader(this.text, {super.key});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      header: true,
      child: Padding(
        padding: const EdgeInsetsDirectional.only(
          start: AppSpacing.lg,
          end: AppSpacing.lg,
          top: AppSpacing.xl,
          bottom: AppSpacing.xs,
        ),
        child: Text(
          text,
          style: theme.textTheme.labelLarge?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

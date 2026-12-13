import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/status_colors.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/usage/reset_time.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_skeleton.dart';
import 'package:voxa/presentation/screens/profile_screen.dart';

/// Today's usage on Profile: the chat and image bars, the images-off note,
/// the skeleton while loading and the error with Retry (spec 008 AC15).
class ProfileUsageSection extends ConsumerWidget {
  const ProfileUsageSection({
    super.key,
    required this.usage,
    required this.onRetry,
  });

  final AsyncValue<Usage> usage;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final value = usage.value;
    if (value == null) {
      if (usage.hasError) return _UsageError(onRetry: onRetry);
      return const _UsageSkeleton();
    }
    final chat = value.chat;
    final image = value.image;
    final resetsAt = value.resetsAt;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (chat != null)
          _UsageBar(label: ProfileScreen.chatLabel, count: chat),
        const SizedBox(height: AppSpacing.lg),
        if (!value.imageGenerationEnabled)
          const _ImagesOff()
        else if (image != null)
          _UsageBar(label: ProfileScreen.imagesLabel, count: image),
        if (resetsAt != null) ...[
          const SizedBox(height: AppSpacing.lg),
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.schedule_outlined,
                size: scaledIconSize(context, AppSizes.iconSm),
                color: theme.colorScheme.onSurfaceVariant,
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: Text(
                  resetsAtLine(context, resetsAt, ref.read(clockProvider)()),
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
        ],
        // A failed refresh keeps the counts and says so quietly.
        if (usage.hasError) ...[
          const SizedBox(height: AppSpacing.md),
          _UsageError(onRetry: onRetry),
        ],
      ],
    );
  }
}

/// One daily limit: label and "x / y", a bar, and from 80 % a status line
/// (icon and text, never color alone). One semantics label for the lot.
class _UsageBar extends StatelessWidget {
  const _UsageBar({required this.label, required this.count});

  final String label;
  final UsageCount count;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final status = StatusColors.of(context);
    final tone = count.full
        ? status.danger
        : count.nearLimit
        ? status.warning
        : null;
    final barColor = tone?.color ?? scheme.primary;
    return Semantics(
      container: true,
      label: ProfileScreen.barSemantics(label, count),
      child: ExcludeSemantics(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              crossAxisAlignment: WrapCrossAlignment.end,
              spacing: AppSpacing.sm,
              children: [
                Text(label, style: theme.textTheme.bodyLarge),
                Text(
                  ProfileScreen.usedOf(count.used, count.limit),
                  style: theme.textTheme.labelLarge?.copyWith(
                    color: scheme.onSurfaceVariant,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            ClipRRect(
              borderRadius: BorderRadius.circular(AppRadius.sm),
              child: LinearProgressIndicator(
                value: count.fraction,
                minHeight: AppSpacing.sm,
                color: barColor,
                backgroundColor: scheme.surfaceContainerHighest,
              ),
            ),
            if (tone != null) ...[
              const SizedBox(height: AppSpacing.sm),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    count.full ? Icons.block_outlined : Icons.error_outline,
                    size: scaledIconSize(context, AppSizes.iconSm),
                    color: tone.color,
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: Text(
                      count.full ? ProfileScreen.full : ProfileScreen.nearLimit,
                      style: theme.textTheme.bodyMedium?.copyWith(
                        color: scheme.onSurface,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

/// Images turned off on the server: a calm note, not an error.
class _ImagesOff extends StatelessWidget {
  const _ImagesOff();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      container: true,
      label: '${ProfileScreen.imagesOff}. ${ProfileScreen.imagesOffHint}',
      child: ExcludeSemantics(
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(
              Icons.image_not_supported_outlined,
              size: scaledIconSize(context, AppSizes.iconMd),
              color: theme.colorScheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.md),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    ProfileScreen.imagesOff,
                    style: theme.textTheme.titleMedium,
                  ),
                  const SizedBox(height: AppSpacing.xs),
                  Text(
                    ProfileScreen.imagesOffHint,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: theme.colorScheme.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _UsageSkeleton extends StatelessWidget {
  const _UsageSkeleton();

  @override
  Widget build(BuildContext context) {
    return const AppSkeleton(
      semanticsLabel: ProfileScreen.loadingUsage,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _UsageBar(
            label: ProfileScreen.chatLabel,
            count: UsageCount(used: 12, limit: 30),
          ),
          SizedBox(height: AppSpacing.lg),
          _UsageBar(
            label: ProfileScreen.imagesLabel,
            count: UsageCount(used: 1, limit: 5),
          ),
        ],
      ),
    );
  }
}

class _UsageError extends StatelessWidget {
  const _UsageError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          Icon(
            Icons.error_outline,
            size: scaledIconSize(context, AppSizes.iconSm),
            color: theme.colorScheme.error,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              ProfileScreen.usageError,
              style: theme.textTheme.bodyMedium,
            ),
          ),
          TextButton(
            onPressed: onRetry,
            child: const Text(ProfileScreen.retry),
          ),
        ],
      ),
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';

/// What a reported reply or image shows instead of itself (spec 010): a quiet
/// line saying it is hidden, and "Show" for the user who wants to see it
/// anyway. Read as one sentence plus a button by screen readers.
class ReportedNotice extends StatelessWidget {
  const ReportedNotice({
    super.key,
    required this.isImage,
    required this.onShow,
  });

  final bool isImage;
  final VoidCallback onShow;

  static const String replyHidden = 'You reported this reply. It’s hidden.';
  static const String imageHidden = 'You reported this image. It’s hidden.';
  static const String show = 'Show';
  static String showHint(bool isImage) =>
      isImage ? 'Show the reported image' : 'Show the reported reply';

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final muted = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Row(
        children: [
          Icon(
            Icons.visibility_off_outlined,
            size: AppSizes.iconSm,
            color: muted,
          ),
          const SizedBox(width: AppSpacing.sm),
          Expanded(
            child: Text(
              isImage ? imageHidden : replyHidden,
              style: theme.textTheme.bodyMedium?.copyWith(color: muted),
            ),
          ),
          Semantics(
            hint: showHint(isImage),
            child: TextButton(onPressed: onShow, child: const Text(show)),
          ),
        ],
      ),
    );
  }
}

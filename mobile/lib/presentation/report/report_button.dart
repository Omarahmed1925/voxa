import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_sizes.dart';

/// The report entry beside an AI reply or image (spec 010 AC5): a quiet flag,
/// muted so it never competes with the content, with a 48dp target and a
/// tooltip that is also its screen-reader label.
class ReportButton extends StatelessWidget {
  const ReportButton({
    super.key,
    required this.isImage,
    required this.onPressed,
  });

  final bool isImage;
  final VoidCallback onPressed;

  static const String reportReply = 'Report reply';
  static const String reportImage = 'Report image';

  @override
  Widget build(BuildContext context) {
    return IconButton(
      tooltip: isImage ? reportImage : reportReply,
      onPressed: onPressed,
      // iconMd (round-2 UI review): the thin outlined glyph at 20dp read faint
      // on the dark ground although its colour passes (8.7:1 dark, 6.9:1
      // light against surface; non-text minimum 3:1).
      iconSize: AppSizes.iconMd,
      color: Theme.of(context).colorScheme.onSurfaceVariant,
      constraints: const BoxConstraints(
        minWidth: AppSizes.minTouchTarget,
        minHeight: AppSizes.minTouchTarget,
      ),
      icon: const Icon(Icons.outlined_flag),
    );
  }
}

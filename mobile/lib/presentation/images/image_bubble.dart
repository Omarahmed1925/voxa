import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/presentation/images/image_viewer.dart';
import 'package:voxa/presentation/report/report_button.dart';
import 'package:voxa/widgets/api_image.dart';

/// The assistant's bubble shape (start-aligned, small tail at the bottom
/// start), with the image edge to edge on top and the prompt as a caption.
class _ImageBubbleFrame extends StatelessWidget {
  const _ImageBubbleFrame({
    required this.image,
    required this.caption,
    this.trailing,
    this.wrap,
  });

  final Widget image;
  final Widget caption;

  /// Beside the bubble's bottom end (the report button), outside [wrap].
  final Widget? trailing;

  /// Wraps the bubble itself (its semantics), not [trailing].
  final Widget Function(Widget bubble)? wrap;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const radius = Radius.circular(AppRadius.lg);
    const tail = Radius.circular(AppRadius.sm);
    final shape = const BorderRadiusDirectional.only(
      topStart: radius,
      topEnd: radius,
      bottomStart: tail,
      bottomEnd: radius,
    ).resolve(Directionality.of(context));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: LayoutBuilder(
          builder: (context, constraints) => _withTrailing(
            ConstrainedBox(
              // 004's rule (a share of the column), and never wider than a
              // picture needs to be on a tablet; room for [trailing] beside it.
              constraints: BoxConstraints(
                maxWidth: (constraints.maxWidth * AppSizes.bubbleMaxWidthFactor)
                    .clamp(0, AppSizes.imageBubbleMaxWidth)
                    .clamp(
                      0,
                      constraints.maxWidth -
                          (trailing == null ? 0 : AppSizes.minTouchTarget),
                    )
                    .toDouble(),
              ),
              // A hairline edge: an image with a light background still reads
              // as a bubble, not as part of the page.
              child: DecoratedBox(
                position: DecorationPosition.foreground,
                decoration: BoxDecoration(
                  border: Border.all(
                    color: scheme.outlineVariant,
                    width: AppSizes.hairline,
                  ),
                  borderRadius: shape,
                ),
                child: ClipRRect(
                  borderRadius: shape,
                  child: ColoredBox(
                    color: scheme.surfaceContainerHigh,
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        AspectRatio(aspectRatio: 1, child: image),
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            horizontal: AppSpacing.lg,
                            vertical: AppSpacing.md,
                          ),
                          child: caption,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _withTrailing(Widget bubble) {
    final wrapped = wrap == null ? bubble : wrap!(bubble);
    final trailing = this.trailing;
    if (trailing == null) return wrapped;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Flexible(child: wrapped),
        trailing,
      ],
    );
  }
}

TextStyle? _captionStyle(BuildContext context) {
  final theme = Theme.of(context);
  return theme.textTheme.bodyMedium?.copyWith(
    color: theme.colorScheme.onSurfaceVariant,
  );
}

/// A generated image in the chat (spec 007 AC23). Tap opens the viewer. One
/// screen-reader node: "Generated image: [prompt]", a button. Never read
/// aloud by TTS (the voice flow skips image replies).
class ImageBubble extends StatelessWidget {
  const ImageBubble({
    super.key,
    required this.messageId,
    required this.path,
    required this.prompt,
    this.onReport,
  });

  final String messageId;
  final String path;
  final String prompt;

  /// Shows the report button beside the bubble (spec 010); `null` hides it
  /// (already reported).
  final VoidCallback? onReport;

  static const String openHint = 'Open full screen';

  /// Long prompts are cut in the bubble; the viewer and semantics hold all.
  static const int captionMaxLines = 3;

  @override
  Widget build(BuildContext context) {
    final tag = imageHeroTag('chat', path);
    final onReport = this.onReport;
    return _ImageBubbleFrame(
      wrap: (bubble) => Semantics(
        button: true,
        label: generatedImageLabel(prompt),
        onTapHint: openHint,
        excludeSemantics: true,
        child: bubble,
      ),
      trailing: onReport == null
          ? null
          : ReportButton(isImage: true, onPressed: onReport),
      image: Material(
        type: MaterialType.transparency,
        child: InkWell(
          onTap: () => unawaited(
            ImageViewer.open(context, path: path, prompt: prompt, heroTag: tag),
          ),
          child: HeroMode(
            enabled: !AppMotion.reduced(context),
            child: Hero(
              tag: tag,
              // Decoded at the bubble's size, not the file's (like the
              // Gallery tiles); the viewer decodes the full image.
              child: LayoutBuilder(
                builder: (context, constraints) => ApiImage(
                  path: path,
                  cacheWidth:
                      (constraints.maxWidth *
                              MediaQuery.devicePixelRatioOf(context))
                          .round(),
                ),
              ),
            ),
          ),
        ),
      ),
      caption: Text(
        prompt,
        maxLines: captionMaxLines,
        overflow: TextOverflow.ellipsis,
        style: _captionStyle(context),
      ),
    );
  }
}

/// "Creating your image" (spec 007 AC28): a square skeleton tile shimmering
/// with a still image mark, for up to about a minute (no spinner). When motion
/// is reduced the tile is a still tone and the mark an hourglass. One
/// live-region label for screen readers.
class ImagePendingBubble extends StatelessWidget {
  const ImagePendingBubble({super.key});

  static const String label = 'Creating your image';

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduced = AppMotion.reduced(context);
    return Semantics(
      liveRegion: true,
      label: label,
      excludeSemantics: true,
      child: _ImageBubbleFrame(
        image: Stack(
          fit: StackFit.expand,
          children: [
            Skeletonizer(
              ignoreContainers: true,
              child: Skeleton.leaf(
                child: ColoredBox(color: scheme.surfaceContainerHighest),
              ),
            ),
            Center(
              child: Icon(
                // Reduced motion: no shimmer, so the mark says "waiting".
                reduced
                    ? Icons.hourglass_empty_outlined
                    : Icons.auto_awesome_outlined,
                size: AppSizes.iconMaxScaled,
                color: scheme.onSurfaceVariant,
              ),
            ),
          ],
        ),
        caption: Row(
          children: [
            Icon(
              Icons.image_outlined,
              size: AppSizes.iconSm,
              color: scheme.onSurfaceVariant,
            ),
            const SizedBox(width: AppSpacing.sm),
            Expanded(child: Text(label, style: _captionStyle(context))),
          ],
        ),
      ),
    );
  }
}

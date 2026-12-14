import 'dart:async';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/app_theme.dart';
import 'package:voxa/presentation/report/report_button.dart';
import 'package:voxa/widgets/api_image.dart';

/// The semantic label of a generated image everywhere it shows.
String generatedImageLabel(String prompt) => 'Generated image: $prompt';

/// The Hero tag of an image: the same picture in a bubble or a Gallery tile
/// flies into the viewer. [scope] keeps tags unique per screen.
Object imageHeroTag(String scope, String path) => 'image:$scope:$path';

/// Full-screen image (spec 007 AC24): the cached image on a scrim, always in
/// the dark theme, pinch to zoom (double tap resets), a 48dp Close, the back
/// gesture closes. The prompt shows at the bottom. From the Gallery it also
/// offers "Go to conversation".
class ImageViewer extends StatefulWidget {
  const ImageViewer({
    super.key,
    required this.path,
    required this.prompt,
    required this.heroTag,
    this.onOpenConversation,
    this.onReport,
  });

  final String path;
  final String prompt;
  final Object heroTag;

  /// Shown as "Go to conversation" when set; the viewer closes first.
  final VoidCallback? onOpenConversation;

  /// Shows the report button (spec 010). Runs the report flow from the
  /// viewer; `true` (reported) closes the viewer, so the hidden tile shows.
  final Future<bool> Function(BuildContext context)? onReport;

  static const String closeLabel = 'Close';
  static const String openConversationLabel = 'Go to conversation';

  /// Opens the viewer over the current screen: a fade (none when motion is
  /// reduced), and the Hero only with motion on.
  static Future<void> open(
    BuildContext context, {
    required String path,
    required String prompt,
    required Object heroTag,
    VoidCallback? onOpenConversation,
    Future<bool> Function(BuildContext context)? onReport,
  }) {
    final duration = AppMotion.resolve(context, AppMotion.of(context).medium);
    return Navigator.of(context).push(
      PageRouteBuilder<void>(
        opaque: false,
        transitionDuration: duration,
        reverseTransitionDuration: duration,
        pageBuilder: (context, _, _) => ImageViewer(
          path: path,
          prompt: prompt,
          heroTag: heroTag,
          onOpenConversation: onOpenConversation,
          onReport: onReport,
        ),
        transitionsBuilder: (context, animation, _, child) =>
            FadeTransition(opacity: animation, child: child),
      ),
    );
  }

  @override
  State<ImageViewer> createState() => _ImageViewerState();
}

class _ImageViewerState extends State<ImageViewer> {
  final TransformationController _zoom = TransformationController();

  @override
  void dispose() {
    _zoom.dispose();
    super.dispose();
  }

  void _close() => Navigator.of(context).maybePop();

  Future<void> _report(Future<bool> Function(BuildContext) report) async {
    final reported = await report(context);
    if (reported && mounted) _close();
  }

  @override
  Widget build(BuildContext context) {
    final onOpenConversation = widget.onOpenConversation;
    final onReport = widget.onReport;
    return Theme(
      data: AppTheme.dark,
      child: Builder(
        builder: (context) {
          final theme = Theme.of(context);
          final scheme = theme.colorScheme;
          return AnnotatedRegion<SystemUiOverlayStyle>(
            value: SystemUiOverlayStyle.light,
            child: Scaffold(
              backgroundColor: scheme.scrim,
              body: SafeArea(
                child: Column(
                  children: [
                    Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.xs,
                      ),
                      child: Row(
                        children: [
                          // High contrast on the black scrim: near-white on a
                          // raised circle (the image can be dark too).
                          IconButton(
                            tooltip: ImageViewer.closeLabel,
                            iconSize: AppSizes.iconMd,
                            constraints: const BoxConstraints(
                              minWidth: AppSizes.minTouchTarget,
                              minHeight: AppSizes.minTouchTarget,
                            ),
                            // A hairline outline gives the disc a defined
                            // edge on the black scrim (007 UI review).
                            style: IconButton.styleFrom(
                              foregroundColor: scheme.onSurface,
                              backgroundColor: scheme.surfaceContainerHigh,
                              side: BorderSide(
                                color: scheme.outline,
                                width: AppSizes.hairline,
                              ),
                            ),
                            onPressed: _close,
                            icon: const Icon(Icons.close),
                          ),
                          const Spacer(),
                          if (onReport != null)
                            IconButton(
                              tooltip: ReportButton.reportImage,
                              iconSize: AppSizes.iconMd,
                              color: scheme.onSurface,
                              constraints: const BoxConstraints(
                                minWidth: AppSizes.minTouchTarget,
                                minHeight: AppSizes.minTouchTarget,
                              ),
                              onPressed: () => unawaited(_report(onReport)),
                              icon: const Icon(Icons.outlined_flag),
                            ),
                          if (onOpenConversation != null)
                            Flexible(
                              child: TextButton.icon(
                                style: TextButton.styleFrom(
                                  minimumSize: const Size(
                                    AppSizes.minTouchTarget,
                                    AppSizes.minTouchTarget,
                                  ),
                                ),
                                onPressed: () {
                                  Navigator.of(context).pop();
                                  onOpenConversation();
                                },
                                icon: const Icon(Icons.forum_outlined),
                                label: const Text(
                                  ImageViewer.openConversationLabel,
                                  overflow: TextOverflow.ellipsis,
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    Expanded(
                      child: Semantics(
                        image: true,
                        label: generatedImageLabel(widget.prompt),
                        child: GestureDetector(
                          onDoubleTap: () => _zoom.value = Matrix4.identity(),
                          child: InteractiveViewer(
                            transformationController: _zoom,
                            maxScale: AppSizes.viewerMaxScale,
                            child: Center(
                              child: AspectRatio(
                                aspectRatio: 1,
                                child: HeroMode(
                                  enabled: !AppMotion.reduced(context),
                                  child: Hero(
                                    tag: widget.heroTag,
                                    child: ApiImage(
                                      path: widget.path,
                                      fit: BoxFit.contain,
                                      onDarkScrim: true,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ),
                    // The prompt in near-white (about 16:1 on the scrim),
                    // wrapping at any text size; long ones scroll in a strip.
                    ConstrainedBox(
                      constraints: BoxConstraints(
                        maxHeight:
                            MediaQuery.sizeOf(context).height *
                            AppSizes.viewerCaptionMaxHeightFactor,
                      ),
                      child: SingleChildScrollView(
                        // Extra room at the bottom keeps the caption clear of
                        // the home indicator (007 UI review).
                        padding: const EdgeInsets.fromLTRB(
                          AppSpacing.lg,
                          AppSpacing.md,
                          AppSpacing.lg,
                          AppSpacing.xl,
                        ),
                        child: ExcludeSemantics(
                          child: Text(
                            widget.prompt,
                            textAlign: TextAlign.center,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: scheme.onSurface,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          );
        },
      ),
    );
  }
}

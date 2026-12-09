import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/widgets/app_skeleton.dart';

/// A generated image from the API ([path] like `/api/v1/images/{id}`), from
/// the disk and memory cache (the auth interceptor adds the token). Fills its
/// box: a skeleton until the bytes arrive, then a short fade in; a failure
/// shows an icon and "Couldn't load image", and a tap tries again. Never a
/// broken box. The caller gives the semantics (the image itself has none).
class ApiImage extends ConsumerStatefulWidget {
  const ApiImage({
    super.key,
    required this.path,
    this.fit = BoxFit.cover,
    this.cacheWidth,
    this.onDarkScrim = false,
  });

  final String path;
  final BoxFit fit;

  /// Decode at most this many pixels wide in memory (Gallery tiles).
  final int? cacheWidth;

  /// In the full-screen viewer: a centred square skeleton, light-on-dark
  /// error.
  final bool onDarkScrim;

  static const String failedLabel = "Couldn't load image";
  static const String loadingLabel = 'Loading image';
  static const String retryHint = 'Try again';

  @override
  ConsumerState<ApiImage> createState() => _ApiImageState();
}

class _ApiImageState extends ConsumerState<ApiImage> {
  /// Bumped by a retry so the image is asked for again.
  int _attempt = 0;

  Future<void> _retry(ImageProvider image) async {
    await image.evict();
    if (mounted) setState(() => _attempt++);
  }

  @override
  Widget build(BuildContext context) {
    final image = ref.watch(apiImageProvider)(
      widget.path,
      cacheWidth: widget.cacheWidth,
    );
    final duration = AppMotion.resolve(context, AppMotion.of(context).short);
    return SizedBox.expand(
      child: Image(
        key: ValueKey(_attempt),
        image: image,
        fit: widget.fit,
        gaplessPlayback: true,
        excludeFromSemantics: true,
        frameBuilder: (context, child, frame, synchronous) {
          if (synchronous) return child;
          return AnimatedSwitcher(
            duration: duration,
            child: frame == null
                ? _Placeholder(onDarkScrim: widget.onDarkScrim)
                : KeyedSubtree(key: const ValueKey('image'), child: child),
          );
        },
        errorBuilder: (context, _, _) => _Failed(
          onDarkScrim: widget.onDarkScrim,
          onRetry: () => _retry(image),
        ),
      ),
    );
  }
}

class _Placeholder extends StatelessWidget {
  const _Placeholder({required this.onDarkScrim});

  final bool onDarkScrim;

  @override
  Widget build(BuildContext context) {
    final tile = AppSkeleton(
      semanticsLabel: ApiImage.loadingLabel,
      child: Skeleton.leaf(
        child: ColoredBox(
          color: Theme.of(context).colorScheme.surfaceContainerHighest,
          child: const SizedBox.expand(),
        ),
      ),
    );
    if (onDarkScrim) {
      // The viewer: a square skeleton tile where the (square) image will be,
      // not the whole black screen. Still when motion is reduced.
      return Center(child: AspectRatio(aspectRatio: 1, child: tile));
    }
    return tile;
  }
}

/// Icon and one line, scaled down to fit any tile at any text size.
class _Failed extends StatelessWidget {
  const _Failed({required this.onDarkScrim, required this.onRetry});

  final bool onDarkScrim;
  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final color = scheme.onSurfaceVariant;
    return Semantics(
      button: true,
      label: ApiImage.failedLabel,
      hint: ApiImage.retryHint,
      excludeSemantics: true,
      child: Material(
        color: onDarkScrim
            ? Colors.transparent
            : scheme.surfaceContainerHighest,
        child: InkWell(
          onTap: onRetry,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Icon(
                      Icons.image_not_supported_outlined,
                      size: AppSizes.iconMd,
                      color: color,
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Text(
                      ApiImage.failedLabel,
                      style: theme.textTheme.bodySmall?.copyWith(color: color),
                    ),
                    const SizedBox(height: AppSpacing.xs),
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.refresh_outlined,
                          size: AppSizes.iconSm,
                          color: scheme.primary,
                        ),
                        const SizedBox(width: AppSpacing.xs),
                        Text(
                          ApiImage.retryHint,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: scheme.primary,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

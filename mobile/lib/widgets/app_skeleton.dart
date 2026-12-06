import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:voxa/core/theme/app_motion.dart';

/// `MaterialApp.builder` that configures every `Skeletonizer` from the theme
/// (DESIGN_SYSTEM.md, Loading): theme brightness, not the platform's; a slow
/// shimmer from two surface tones; a solid tone when motion is reduced.
Widget appSkeletonConfig(BuildContext context, Widget? child) {
  final theme = Theme.of(context);
  final scheme = theme.colorScheme;
  final motion = AppMotion.of(context);
  final reduced = AppMotion.reduced(context);
  return SkeletonizerConfig(
    data: SkeletonizerConfigData(
      brightness: theme.brightness,
      effectResolver: (_) => reduced
          ? SolidColorEffect(color: scheme.surfaceContainerHighest)
          : ShimmerEffect(
              baseColor: scheme.surfaceContainerHighest,
              highlightColor: scheme.surfaceContainerLow,
              duration: motion.skeletonCycle,
            ),
    ),
    child: child ?? const SizedBox.shrink(),
  );
}

/// Wraps placeholder content shaped like the real content. Screen readers
/// hear one [semanticsLabel] ("Loading conversations"), never the fake text.
class AppSkeleton extends StatelessWidget {
  const AppSkeleton({
    super.key,
    required this.semanticsLabel,
    required this.child,
  });

  final String semanticsLabel;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      label: semanticsLabel,
      container: true,
      child: ExcludeSemantics(
        child: Skeletonizer(ignoreContainers: true, child: child),
      ),
    );
  }
}

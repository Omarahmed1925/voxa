import 'package:animations/animations.dart';
import 'package:material_ui/material_ui.dart';

/// Motion tokens (DESIGN_SYSTEM.md, Motion). Durations match M3
/// `Durations.short3`, `.medium1` and `.medium4`; curves are M3 `Easing`.
/// Read with `AppMotion.of(context)`, and check [reduced] before animating.
@immutable
class AppMotion extends ThemeExtension<AppMotion> {
  const AppMotion({
    required this.short,
    required this.medium,
    required this.long,
    required this.standard,
    required this.enter,
    required this.exit,
    required this.loadingDelay,
    required this.skeletonCycle,
    required this.toastVisible,
    required this.toastVisibleWithAction,
  });

  /// Small in-place changes: press, color, icon swap.
  final Duration short;

  /// State switches, toasts, page transitions.
  final Duration medium;

  /// Larger surfaces entering (dialogs, sheets).
  final Duration long;

  /// In-place change curve.
  final Curve standard;

  /// Entering curve (decelerate).
  final Curve enter;

  /// Exiting curve (accelerate).
  final Curve exit;

  /// Loading shows nothing for this long, so fast loads never flash a skeleton.
  final Duration loadingDelay;

  /// One shimmer pass of a skeleton.
  final Duration skeletonCycle;

  /// How long a toast stays without and with an action.
  final Duration toastVisible;
  final Duration toastVisibleWithAction;

  static const AppMotion tokens = AppMotion(
    short: Duration(milliseconds: 150),
    medium: Duration(milliseconds: 250),
    long: Duration(milliseconds: 400),
    standard: Easing.standard,
    enter: Easing.emphasizedDecelerate,
    exit: Easing.standardAccelerate,
    loadingDelay: Duration(milliseconds: 200),
    skeletonCycle: Duration(milliseconds: 1600),
    toastVisible: Duration(seconds: 4),
    toastVisibleWithAction: Duration(seconds: 7),
  );

  static AppMotion of(BuildContext context) =>
      Theme.of(context).extension<AppMotion>() ?? tokens;

  /// The one reduced-motion check. Android "Remove animations" sets
  /// `disableAnimations`; iOS Reduce Motion sets `reduceMotion` only.
  static bool reduced(BuildContext context) =>
      (MediaQuery.maybeDisableAnimationsOf(context) ?? false) ||
      (MediaQuery.maybeReduceMotionOf(context) ?? false);

  /// [duration], or zero when the user asked for reduced motion.
  static Duration resolve(BuildContext context, Duration duration) =>
      reduced(context) ? Duration.zero : duration;

  /// Page transitions, set once in the theme: shared axis (horizontal) for
  /// forward navigation, a plain fade when motion is reduced.
  static const PageTransitionsTheme pageTransitions = PageTransitionsTheme(
    builders: {
      TargetPlatform.android: AppPageTransitionsBuilder(),
      TargetPlatform.iOS: AppPageTransitionsBuilder(),
      TargetPlatform.fuchsia: AppPageTransitionsBuilder(),
      TargetPlatform.linux: AppPageTransitionsBuilder(),
      TargetPlatform.macOS: AppPageTransitionsBuilder(),
      TargetPlatform.windows: AppPageTransitionsBuilder(),
    },
  );

  @override
  AppMotion copyWith({
    Duration? short,
    Duration? medium,
    Duration? long,
    Curve? standard,
    Curve? enter,
    Curve? exit,
    Duration? loadingDelay,
    Duration? skeletonCycle,
    Duration? toastVisible,
    Duration? toastVisibleWithAction,
  }) => AppMotion(
    short: short ?? this.short,
    medium: medium ?? this.medium,
    long: long ?? this.long,
    standard: standard ?? this.standard,
    enter: enter ?? this.enter,
    exit: exit ?? this.exit,
    loadingDelay: loadingDelay ?? this.loadingDelay,
    skeletonCycle: skeletonCycle ?? this.skeletonCycle,
    toastVisible: toastVisible ?? this.toastVisible,
    toastVisibleWithAction:
        toastVisibleWithAction ?? this.toastVisibleWithAction,
  );

  /// Durations and curves do not interpolate; the closer end wins.
  @override
  AppMotion lerp(covariant AppMotion? other, double t) =>
      other == null || t < 0.5 ? this : other;
}

/// Shared-axis page transition that honors reduced motion.
class AppPageTransitionsBuilder extends PageTransitionsBuilder {
  const AppPageTransitionsBuilder();

  static const SharedAxisPageTransitionsBuilder _sharedAxis =
      SharedAxisPageTransitionsBuilder(
        transitionType: SharedAxisTransitionType.horizontal,
      );

  @override
  Duration get transitionDuration => AppMotion.tokens.medium;

  @override
  Widget buildTransitions<T>(
    PageRoute<T> route,
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) {
    if (AppMotion.reduced(context)) {
      return FadeTransition(opacity: animation, child: child);
    }
    return _sharedAxis.buildTransitions(
      route,
      context,
      animation,
      secondaryAnimation,
      child,
    );
  }
}

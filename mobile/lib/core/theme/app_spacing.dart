import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';

/// Spacing scale on a 4dp grid (DESIGN_SYSTEM.md, Spacing). Every gap, padding
/// and margin is one of these values.
abstract final class AppSpacing {
  static const double xs = 4;
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 24;
  static const double xxl = 32;
  static const double xxxl = 48;

  // Role names, kept for the existing screens. Each is a value of the scale.
  static const double small = sm;
  static const double inner = md;
  static const double item = lg;
  static const double screen = xl;
  static const double section = xxl;

  /// Field and banner corners: the same value as [AppRadius.md].
  static const double cornerRadius = AppRadius.md;

  /// Forms stay readable on wide screens (tablets, landscape).
  static const double formMaxWidth = AppSizes.formMaxWidth;
}

/// Shared spacing tokens (logical pixels), so screens line up with each other.
class AppSpacing {
  const AppSpacing._();

  static const double small = 8;
  static const double inner = 12;
  static const double item = 16;
  static const double screen = 24;
  static const double section = 32;

  static const double cornerRadius = 12;

  /// Forms stay readable on wide screens (tablets, landscape).
  static const double formMaxWidth = 480;
}

/// Component tokens and breakpoints (DESIGN_SYSTEM.md, Components and Layout).
abstract final class AppSizes {
  /// Minimum touch target (M3 48dp; also covers the iOS 44pt minimum).
  static const double minTouchTarget = 48;

  /// Height of text buttons, filled buttons and the FAB.
  static const double buttonHeight = 48;

  static const double iconSm = 20;
  static const double iconMd = 24;

  /// The icon of an empty or error state.
  static const double stateIcon = 40;

  /// Spinner inside a button or an inline action.
  static const double spinner = 20;
  static const double spinnerStroke = 2;

  /// Minimum height of a one-line list row; rows grow with large text.
  static const double rowMinHeight = 56;

  /// Readable width of lists and text on medium and expanded windows.
  static const double contentMaxWidth = 680;

  /// Readable width of forms.
  static const double formMaxWidth = 480;

  static const double dialogMinWidth = 280;
  static const double dialogMaxWidth = 420;

  static const double toastMaxWidth = 480;

  /// At most this many toasts are visible; a new one removes the oldest.
  static const int maxVisibleToasts = 2;

  /// Skeleton rows shown in a list footer while the next page loads.
  static const int footerSkeletonRows = 2;

  static const double hairline = 1;

  /// Window width classes (Android window size classes).
  static const double compactMaxWidth = 600;
  static const double expandedMinWidth = 840;
}

/// The width class of the available space; layouts adapt with `LayoutBuilder`,
/// never by device type.
enum WidthClass {
  compact,
  medium,
  expanded;

  static WidthClass of(double width) {
    if (width < AppSizes.compactMaxWidth) return WidthClass.compact;
    if (width < AppSizes.expandedMinWidth) return WidthClass.medium;
    return WidthClass.expanded;
  }
}

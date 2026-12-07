/// Corner radii (DESIGN_SYSTEM.md, Shape). One radius per component type:
/// buttons, fields, toasts and menus use [md]; dialogs and the FAB use [lg].
/// Rows have no radius: they are not cards.
abstract final class AppRadius {
  static const double sm = 8;
  static const double md = 12;
  static const double lg = 16;
  static const double xl = 28;

  /// Fully rounded (circles, the progress track). Not used for buttons.
  static const double full = 999;
}

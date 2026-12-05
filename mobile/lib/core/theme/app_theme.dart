import 'package:material_ui/material_ui.dart';

/// The app's single theme source: one seed color drives both Material 3 schemes.
/// Widgets read colors and text styles from `Theme.of(context)`, never literals.
class AppTheme {
  const AppTheme._();

  static const Color _seedColor = Color(0xFF5B4BDB);

  static final ThemeData light = _build(Brightness.light);
  static final ThemeData dark = _build(Brightness.dark);

  static ThemeData _build(Brightness brightness) {
    return ThemeData(
      useMaterial3: true,
      colorScheme: ColorScheme.fromSeed(
        seedColor: _seedColor,
        brightness: brightness,
      ),
    );
  }
}

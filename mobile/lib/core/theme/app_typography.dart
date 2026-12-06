import 'package:material_ui/material_ui.dart';

/// The type scale. Two families from one superfamily, both bundled assets
/// (SIL OFL 1.1, see `assets/fonts/`):
/// - **Instrument Serif** for display and headline roles: the voice of the
///   app, used for screen titles, dialog titles and empty-state lines.
/// - **Instrument Sans** for everything functional: titles, body, labels.
///
/// Widgets use `Theme.of(context).textTheme.<role>` and `copyWith(color: …)`;
/// never a `TextStyle(fontSize: …)` of their own.
abstract final class AppTypography {
  static const String serif = 'InstrumentSerif';
  static const String sans = 'InstrumentSans';

  static TextTheme textTheme(ColorScheme scheme) {
    return const TextTheme(
      displayLarge: _Role.serif(56, 60, letterSpacing: -0.5),
      displayMedium: _Role.serif(44, 48, letterSpacing: -0.25),
      displaySmall: _Role.serif(36, 40),
      headlineLarge: _Role.serif(32, 38),
      headlineMedium: _Role.serif(28, 34),
      headlineSmall: _Role.serif(24, 30),
      titleLarge: _Role.sans(20, 28, FontWeight.w600),
      titleMedium: _Role.sans(16, 24, FontWeight.w600),
      titleSmall: _Role.sans(14, 20, FontWeight.w600),
      bodyLarge: _Role.sans(16, 24, FontWeight.w400),
      bodyMedium: _Role.sans(14, 20, FontWeight.w400, letterSpacing: 0.1),
      bodySmall: _Role.sans(12, 16, FontWeight.w400, letterSpacing: 0.2),
      labelLarge: _Role.sans(14, 20, FontWeight.w600, letterSpacing: 0.1),
      labelMedium: _Role.sans(12, 16, FontWeight.w500, letterSpacing: 0.3),
      labelSmall: _Role.sans(11, 16, FontWeight.w500, letterSpacing: 0.3),
    ).apply(
      bodyColor: scheme.onSurface,
      displayColor: scheme.onSurface,
      decorationColor: scheme.onSurface,
    );
  }
}

/// A text role: size and line height in logical pixels.
class _Role extends TextStyle {
  const _Role.serif(double size, double lineHeight, {super.letterSpacing})
    : super(
        fontFamily: AppTypography.serif,
        fontWeight: FontWeight.w400,
        fontSize: size,
        height: lineHeight / size,
        leadingDistribution: TextLeadingDistribution.even,
      );

  const _Role.sans(
    double size,
    double lineHeight,
    FontWeight weight, {
    super.letterSpacing,
  }) : super(
         fontFamily: AppTypography.sans,
         fontWeight: weight,
         fontSize: size,
         height: lineHeight / size,
         leadingDistribution: TextLeadingDistribution.even,
       );
}

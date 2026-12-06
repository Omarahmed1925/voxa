import 'package:material_ui/material_ui.dart';

/// Raw color values of the Voxa palette ("paper, ink and one ultramarine").
///
/// These are **inputs to the theme only** (see `DESIGN_SYSTEM.md`, Color).
/// Widgets never import this file; they read `Theme.of(context).colorScheme`
/// and the `StatusColors` extension. Contrast pairs are checked in
/// `test/core/theme/app_palette_contrast_test.dart`.
abstract final class AppPalette {
  /// Light: warm paper surfaces, ink text, ultramarine accent.
  static const ColorScheme light = ColorScheme(
    brightness: Brightness.light,
    // The one accent. Primary action, focus and selection only.
    primary: Color(0xFF2B35C8),
    onPrimary: Color(0xFFFFFFFF),
    primaryContainer: Color(0xFFE1E2FB),
    onPrimaryContainer: Color(0xFF12175A),
    // Secondary and tertiary stay neutral (ink), so the accent keeps its meaning.
    secondary: Color(0xFF4E4B45),
    onSecondary: Color(0xFFFFFFFF),
    secondaryContainer: Color(0xFFE7E3DB),
    onSecondaryContainer: Color(0xFF22201C),
    tertiary: Color(0xFF4E4B45),
    onTertiary: Color(0xFFFFFFFF),
    tertiaryContainer: Color(0xFFE7E3DB),
    onTertiaryContainer: Color(0xFF22201C),
    error: Color(0xFFB3261E),
    onError: Color(0xFFFFFFFF),
    errorContainer: Color(0xFFF9DEDA),
    onErrorContainer: Color(0xFF410E0B),
    // Paper: surfaces are layered by tone, not by shadow or border.
    surface: Color(0xFFF8F6F1),
    onSurface: Color(0xFF1B1A17),
    onSurfaceVariant: Color(0xFF59554E),
    surfaceDim: Color(0xFFDCD8CF),
    surfaceBright: Color(0xFFFBFAF7),
    surfaceContainerLowest: Color(0xFFFFFFFF),
    surfaceContainerLow: Color(0xFFF3F0EA),
    surfaceContainer: Color(0xFFEEEAE3),
    surfaceContainerHigh: Color(0xFFE9E5DD),
    surfaceContainerHighest: Color(0xFFE3DED5),
    outline: Color(0xFF7B766F),
    outlineVariant: Color(0xFFD5D0C6),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFF2F2D29),
    onInverseSurface: Color(0xFFF3F0EA),
    inversePrimary: Color(0xFFB8BCFF),
    // Elevation is shown by surface tone; no tint wash over surfaces.
    surfaceTint: Color(0x00000000),
  );

  /// Dark: warm graphite surfaces, paper text, periwinkle accent.
  static const ColorScheme dark = ColorScheme(
    brightness: Brightness.dark,
    primary: Color(0xFFB4B9FF),
    onPrimary: Color(0xFF151A63),
    primaryContainer: Color(0xFF2C34A6),
    onPrimaryContainer: Color(0xFFE1E2FF),
    secondary: Color(0xFFCFC9BF),
    onSecondary: Color(0xFF2A2824),
    secondaryContainer: Color(0xFF3A3732),
    onSecondaryContainer: Color(0xFFE9E4DB),
    tertiary: Color(0xFFCFC9BF),
    onTertiary: Color(0xFF2A2824),
    tertiaryContainer: Color(0xFF3A3732),
    onTertiaryContainer: Color(0xFFE9E4DB),
    error: Color(0xFFFFB4AB),
    onError: Color(0xFF690005),
    errorContainer: Color(0xFF93000A),
    onErrorContainer: Color(0xFFFFDAD6),
    surface: Color(0xFF141311),
    onSurface: Color(0xFFECE8E1),
    onSurfaceVariant: Color(0xFFB7B1A7),
    surfaceDim: Color(0xFF141311),
    surfaceBright: Color(0xFF3A3733),
    surfaceContainerLowest: Color(0xFF0F0E0C),
    surfaceContainerLow: Color(0xFF1C1A17),
    surfaceContainer: Color(0xFF211F1C),
    surfaceContainerHigh: Color(0xFF2B2925),
    surfaceContainerHighest: Color(0xFF36332F),
    outline: Color(0xFF8C867D),
    outlineVariant: Color(0xFF403D38),
    shadow: Color(0xFF000000),
    scrim: Color(0xFF000000),
    inverseSurface: Color(0xFFECE8E1),
    onInverseSurface: Color(0xFF2F2D29),
    inversePrimary: Color(0xFF2B35C8),
    surfaceTint: Color(0x00000000),
  );
}

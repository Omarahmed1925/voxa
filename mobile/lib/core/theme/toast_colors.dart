import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_palette.dart';
import 'package:voxa/core/theme/status_colors.dart';

/// The "ink" toast (DESIGN_SYSTEM.md §7, owner's decision 2026-12-06): one
/// neutral card on the inverse surface (dark on the light theme, light on the
/// dark theme). Status is carried by the icon color only; an error also gets a
/// faintly tinted surface. Icon colors are the opposite theme's status colors,
/// which are designed for that surface. Read with `ToastColors.of(context)`.
@immutable
class ToastColors extends ThemeExtension<ToastColors> {
  const ToastColors({
    required this.surface,
    required this.errorSurface,
    required this.onSurface,
    required this.action,
    required this.success,
    required this.info,
    required this.warning,
    required this.error,
  });

  final Color surface;
  final Color errorSurface;
  final Color onSurface;
  final Color action;
  final Color success;
  final Color info;
  final Color warning;
  final Color error;

  /// Light theme: a dark ink card.
  static final ToastColors light = ToastColors(
    surface: AppPalette.light.inverseSurface,
    errorSurface: const Color(0xFF3D2A27),
    onSurface: AppPalette.light.onInverseSurface,
    action: AppPalette.light.inversePrimary,
    success: StatusColors.dark.success.color,
    info: StatusColors.dark.info.color,
    warning: StatusColors.dark.warning.color,
    error: StatusColors.dark.danger.color,
  );

  /// Dark theme: a light paper card.
  static final ToastColors dark = ToastColors(
    surface: AppPalette.dark.inverseSurface,
    errorSurface: const Color(0xFFF2DDD8),
    onSurface: AppPalette.dark.onInverseSurface,
    action: AppPalette.dark.inversePrimary,
    success: StatusColors.light.success.color,
    info: StatusColors.light.info.color,
    warning: StatusColors.light.warning.color,
    error: StatusColors.light.danger.color,
  );

  static ToastColors forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  static ToastColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<ToastColors>() ?? forBrightness(theme.brightness);
  }

  @override
  ToastColors copyWith({
    Color? surface,
    Color? errorSurface,
    Color? onSurface,
    Color? action,
    Color? success,
    Color? info,
    Color? warning,
    Color? error,
  }) => ToastColors(
    surface: surface ?? this.surface,
    errorSurface: errorSurface ?? this.errorSurface,
    onSurface: onSurface ?? this.onSurface,
    action: action ?? this.action,
    success: success ?? this.success,
    info: info ?? this.info,
    warning: warning ?? this.warning,
    error: error ?? this.error,
  );

  @override
  ToastColors lerp(covariant ToastColors? other, double t) {
    if (other == null) return this;
    return ToastColors(
      surface: Color.lerp(surface, other.surface, t)!,
      errorSurface: Color.lerp(errorSurface, other.errorSurface, t)!,
      onSurface: Color.lerp(onSurface, other.onSurface, t)!,
      action: Color.lerp(action, other.action, t)!,
      success: Color.lerp(success, other.success, t)!,
      info: Color.lerp(info, other.info, t)!,
      warning: Color.lerp(warning, other.warning, t)!,
      error: Color.lerp(error, other.error, t)!,
    );
  }
}

import 'package:material_ui/material_ui.dart';

/// One semantic status: the strong [color] (icons, small accents), the text
/// color that sits on it ([onColor]), and a calm [container] background with
/// its text color ([onContainer]).
@immutable
class StatusTone {
  const StatusTone({
    required this.color,
    required this.onColor,
    required this.container,
    required this.onContainer,
  });

  final Color color;
  final Color onColor;
  final Color container;
  final Color onContainer;

  static StatusTone lerp(StatusTone a, StatusTone b, double t) => StatusTone(
    color: Color.lerp(a.color, b.color, t)!,
    onColor: Color.lerp(a.onColor, b.onColor, t)!,
    container: Color.lerp(a.container, b.container, t)!,
    onContainer: Color.lerp(a.onContainer, b.onContainer, t)!,
  );

  @override
  bool operator ==(Object other) =>
      other is StatusTone &&
      other.color == color &&
      other.onColor == onColor &&
      other.container == container &&
      other.onContainer == onContainer;

  @override
  int get hashCode => Object.hash(color, onColor, container, onContainer);
}

/// Status colors `ColorScheme` lacks (success, warning, info), plus `danger`,
/// which mirrors the scheme's error roles so all four read the same way.
/// Read with `StatusColors.of(context)`.
@immutable
class StatusColors extends ThemeExtension<StatusColors> {
  const StatusColors({
    required this.success,
    required this.warning,
    required this.info,
    required this.danger,
  });

  final StatusTone success;
  final StatusTone warning;
  final StatusTone info;
  final StatusTone danger;

  static const StatusColors light = StatusColors(
    success: StatusTone(
      color: Color(0xFF1D6B3A),
      onColor: Color(0xFFFFFFFF),
      container: Color(0xFFD9EEDD),
      onContainer: Color(0xFF0A2E17),
    ),
    warning: StatusTone(
      color: Color(0xFF8A5200),
      onColor: Color(0xFFFFFFFF),
      container: Color(0xFFF8E6C8),
      onContainer: Color(0xFF2E1B00),
    ),
    info: StatusTone(
      color: Color(0xFF245B78),
      onColor: Color(0xFFFFFFFF),
      container: Color(0xFFD8E8F1),
      onContainer: Color(0xFF0B2433),
    ),
    danger: StatusTone(
      color: Color(0xFFB3261E),
      onColor: Color(0xFFFFFFFF),
      container: Color(0xFFF9DEDA),
      onContainer: Color(0xFF410E0B),
    ),
  );

  static const StatusColors dark = StatusColors(
    success: StatusTone(
      color: Color(0xFF8DD3A1),
      onColor: Color(0xFF0A3018),
      container: Color(0xFF17432A),
      onContainer: Color(0xFFCBEFD4),
    ),
    warning: StatusTone(
      color: Color(0xFFF0BE6E),
      onColor: Color(0xFF3A2400),
      container: Color(0xFF4F3505),
      onContainer: Color(0xFFFBE3BE),
    ),
    info: StatusTone(
      color: Color(0xFF9DC9E4),
      onColor: Color(0xFF0B2C40),
      container: Color(0xFF173E57),
      onContainer: Color(0xFFD5EAF6),
    ),
    danger: StatusTone(
      color: Color(0xFFFFB4AB),
      onColor: Color(0xFF690005),
      container: Color(0xFF93000A),
      onContainer: Color(0xFFFFDAD6),
    ),
  );

  static StatusColors forBrightness(Brightness brightness) =>
      brightness == Brightness.dark ? dark : light;

  /// The theme's status colors; falls back to the set matching the theme's
  /// brightness if a test theme was built without the extension.
  static StatusColors of(BuildContext context) {
    final theme = Theme.of(context);
    return theme.extension<StatusColors>() ?? forBrightness(theme.brightness);
  }

  @override
  StatusColors copyWith({
    StatusTone? success,
    StatusTone? warning,
    StatusTone? info,
    StatusTone? danger,
  }) => StatusColors(
    success: success ?? this.success,
    warning: warning ?? this.warning,
    info: info ?? this.info,
    danger: danger ?? this.danger,
  );

  @override
  StatusColors lerp(covariant StatusColors? other, double t) {
    if (other == null) return this;
    return StatusColors(
      success: StatusTone.lerp(success, other.success, t),
      warning: StatusTone.lerp(warning, other.warning, t),
      info: StatusTone.lerp(info, other.info, t),
      danger: StatusTone.lerp(danger, other.danger, t),
    );
  }
}

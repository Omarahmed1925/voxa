import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';

/// Button roles (DESIGN_SYSTEM.md, Buttons). One primary per screen.
enum AppButtonVariant {
  /// Filled ultramarine: the one main action.
  primary,

  /// Tonal neutral: a real alternative (e.g. "Retry" beside content).
  secondary,

  /// Text only: low-emphasis actions such as "Cancel".
  tertiary,

  /// Filled error color: an action that destroys data ("Delete").
  destructive,

  /// Outlined, error-colored text and border: the entry point to a
  /// destructive flow whose confirmation carries the filled [destructive]
  /// verb (e.g. Profile's "Delete account" opening its dialog). Proposed for
  /// DESIGN_SYSTEM.md (job 008 round 2).
  destructiveOutlined,
}

/// The app's text button. While [loading] it ignores taps, keeps its colors
/// and its width, and shows a spinner in place of the label; screen readers
/// still hear the label plus "In progress".
class AppButton extends StatelessWidget {
  const AppButton({
    super.key,
    required this.label,
    required this.onPressed,
    this.variant = AppButtonVariant.primary,
    this.icon,
    this.loading = false,
  });

  const AppButton.primary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  }) : variant = AppButtonVariant.primary;

  const AppButton.secondary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  }) : variant = AppButtonVariant.secondary;

  const AppButton.tertiary({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  }) : variant = AppButtonVariant.tertiary;

  const AppButton.destructive({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  }) : variant = AppButtonVariant.destructive;

  const AppButton.destructiveOutlined({
    super.key,
    required this.label,
    required this.onPressed,
    this.icon,
    this.loading = false,
  }) : variant = AppButtonVariant.destructiveOutlined;

  static const String loadingValue = 'In progress';

  final String label;

  /// `null` disables the button.
  final VoidCallback? onPressed;
  final AppButtonVariant variant;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final (Color background, Color foreground) = switch (variant) {
      AppButtonVariant.primary => (scheme.primary, scheme.onPrimary),
      AppButtonVariant.secondary => (
        scheme.secondaryContainer,
        scheme.onSecondaryContainer,
      ),
      AppButtonVariant.tertiary => (Colors.transparent, scheme.primary),
      // Dark theme: the error role is a pale salmon with dark text, which
      // reads weak as the confirm verb (008 UI review); the solid deep-red
      // container pair is the stronger destructive fill there.
      AppButtonVariant.destructive =>
        scheme.brightness == Brightness.dark
            ? (scheme.errorContainer, scheme.onErrorContainer)
            : (scheme.error, scheme.onError),
      AppButtonVariant.destructiveOutlined => (
        Colors.transparent,
        scheme.error,
      ),
    };
    // While loading the button is inert but keeps its enabled look.
    final ButtonStyle? loadingStyle = loading
        ? ButtonStyle(
            backgroundColor: WidgetStatePropertyAll(background),
            foregroundColor: WidgetStatePropertyAll(foreground),
          )
        : null;
    final destructiveStyle = variant == AppButtonVariant.destructive
        ? FilledButton.styleFrom(
            backgroundColor: background,
            foregroundColor: foreground,
          )
        : null;
    final outlinedStyle = variant == AppButtonVariant.destructiveOutlined
        ? OutlinedButton.styleFrom(
            foregroundColor: foreground,
            side: BorderSide(
              color: onPressed == null ? scheme.outline : foreground,
            ),
          )
        : null;
    final variantStyle = destructiveStyle ?? outlinedStyle;
    // The loading colors win over the variant's disabled colors.
    final style = loadingStyle?.merge(variantStyle) ?? variantStyle;
    final VoidCallback? effectiveOnPressed = loading ? null : onPressed;
    final child = _ButtonContent(label: label, icon: icon, loading: loading);

    final button = switch (variant) {
      AppButtonVariant.primary || AppButtonVariant.destructive => FilledButton(
        onPressed: effectiveOnPressed,
        style: style,
        child: child,
      ),
      AppButtonVariant.secondary => FilledButton.tonal(
        onPressed: effectiveOnPressed,
        style: style,
        child: child,
      ),
      AppButtonVariant.destructiveOutlined => OutlinedButton(
        onPressed: effectiveOnPressed,
        style: style,
        child: child,
      ),
      AppButtonVariant.tertiary => TextButton(
        onPressed: effectiveOnPressed,
        style: style,
        child: child,
      ),
    };
    return MergeSemantics(
      child: Semantics(value: loading ? loadingValue : null, child: button),
    );
  }
}

class _ButtonContent extends StatelessWidget {
  const _ButtonContent({
    required this.label,
    required this.icon,
    required this.loading,
  });

  final String label;
  final IconData? icon;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final icon = this.icon;
    final content = icon == null
        ? Text(label, textAlign: TextAlign.center)
        : Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: scaledIconSize(context, AppSizes.iconSm)),
              const SizedBox(width: AppSpacing.sm),
              Flexible(child: Text(label, textAlign: TextAlign.center)),
            ],
          );
    // The label keeps its space while the spinner shows, so the width holds.
    return Stack(
      alignment: Alignment.center,
      children: [
        Opacity(
          opacity: loading ? 0 : 1,
          alwaysIncludeSemantics: true,
          child: content,
        ),
        if (loading) const ExcludeSemantics(child: InlineSpinner()),
      ],
    );
  }
}

/// The icon-only button variant: 48dp target, a required [tooltip] that is
/// also its screen-reader label.
class AppIconButton extends StatelessWidget {
  const AppIconButton({
    super.key,
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.loading = false,
  });

  final IconData icon;
  final String tooltip;
  final VoidCallback? onPressed;
  final bool loading;

  @override
  Widget build(BuildContext context) {
    return MergeSemantics(
      child: Semantics(
        value: loading ? AppButton.loadingValue : null,
        child: IconButton(
          tooltip: tooltip,
          onPressed: loading ? null : onPressed,
          icon: loading ? const InlineSpinner() : Icon(icon),
        ),
      ),
    );
  }
}

/// The only spinner in the app: inside buttons and short inline actions,
/// never for a page. Takes the surrounding icon color and draws a faint full
/// track under the arc, so it reads as a spinner at any moment.
class InlineSpinner extends StatelessWidget {
  const InlineSpinner({super.key});

  @override
  Widget build(BuildContext context) {
    final color =
        IconTheme.of(context).color ?? Theme.of(context).colorScheme.primary;
    return SizedBox.square(
      dimension: AppSizes.spinner,
      child: CircularProgressIndicator(
        strokeWidth: AppSizes.spinnerStroke,
        color: color,
        backgroundColor: color.withValues(
          alpha: color.a * AppSizes.spinnerTrackOpacity,
        ),
      ),
    );
  }
}

/// An icon size that grows with the text scale, so an icon next to a label
/// keeps its proportion at large text sizes, up to [AppSizes.iconMaxScaled].
double scaledIconSize(BuildContext context, double base) =>
    MediaQuery.textScalerOf(context)
        .scale(base)
        .clamp(base, math.max(base, AppSizes.iconMaxScaled));

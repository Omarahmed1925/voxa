import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_elevation.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_palette.dart';
import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/app_typography.dart';
import 'package:voxa/core/theme/status_colors.dart';
import 'package:voxa/core/theme/toast_colors.dart';

/// The app's single theme source (DESIGN_SYSTEM.md). One builder makes both
/// brightnesses from the palette, the type scale and the component tokens.
/// Widgets read `Theme.of(context)`, `StatusColors.of(context)`,
/// `ToastColors.of(context)` and `AppMotion.of(context)`; never a literal.
abstract final class AppTheme {
  static final ThemeData light = _build(
    AppPalette.light,
    StatusColors.light,
    ToastColors.light,
  );
  static final ThemeData dark = _build(
    AppPalette.dark,
    StatusColors.dark,
    ToastColors.dark,
  );

  static ThemeData _build(
    ColorScheme scheme,
    StatusColors status,
    ToastColors toast,
  ) {
    final text = AppTypography.textTheme(scheme);
    const buttonShape = RoundedRectangleBorder(
      borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
    );
    const buttonSize = Size(AppSizes.minTouchTarget, AppSizes.buttonHeight);
    const buttonPadding = EdgeInsets.symmetric(horizontal: AppSpacing.xl);
    OutlineInputBorder fieldBorder(Color color, double width) =>
        OutlineInputBorder(
          borderRadius: const BorderRadius.all(
            Radius.circular(AppSpacing.cornerRadius),
          ),
          borderSide: BorderSide(color: color, width: width),
        );

    return ThemeData(
      useMaterial3: true,
      colorScheme: scheme,
      textTheme: text,
      scaffoldBackgroundColor: scheme.surface,
      materialTapTargetSize: MaterialTapTargetSize.padded,
      pageTransitionsTheme: AppMotion.pageTransitions,
      extensions: [status, toast, AppMotion.tokens],
      appBarTheme: AppBarTheme(
        backgroundColor: scheme.surface,
        foregroundColor: scheme.onSurface,
        elevation: AppElevation.level0,
        scrolledUnderElevation: AppElevation.level0,
        centerTitle: false,
        titleTextStyle: text.headlineSmall,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: FilledButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: text.labelLarge,
        ),
      ),
      outlinedButtonTheme: OutlinedButtonThemeData(
        style: OutlinedButton.styleFrom(
          minimumSize: buttonSize,
          padding: buttonPadding,
          shape: buttonShape,
          textStyle: text.labelLarge,
          side: BorderSide(color: scheme.outline),
        ),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(
          minimumSize: buttonSize,
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          shape: buttonShape,
          textStyle: text.labelLarge,
        ),
      ),
      iconButtonTheme: IconButtonThemeData(
        style: IconButton.styleFrom(
          minimumSize: const Size.square(AppSizes.minTouchTarget),
          iconSize: AppSizes.iconMd,
        ),
      ),
      floatingActionButtonTheme: FloatingActionButtonThemeData(
        backgroundColor: scheme.primary,
        foregroundColor: scheme.onPrimary,
        elevation: AppElevation.level1,
        focusElevation: AppElevation.level2,
        hoverElevation: AppElevation.level2,
        highlightElevation: AppElevation.level1,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg)),
        ),
        extendedTextStyle: text.labelLarge,
      ),
      inputDecorationTheme: InputDecorationThemeData(
        border: fieldBorder(scheme.outline, AppSizes.hairline),
        enabledBorder: fieldBorder(scheme.outline, AppSizes.hairline),
        focusedBorder: fieldBorder(scheme.primary, AppSizes.hairline * 2),
        errorBorder: fieldBorder(scheme.error, AppSizes.hairline),
        focusedErrorBorder: fieldBorder(scheme.error, AppSizes.hairline * 2),
        disabledBorder: fieldBorder(scheme.outlineVariant, AppSizes.hairline),
        helperMaxLines: 2,
        errorMaxLines: 3,
      ),
      // The report sheet (spec 010): like a dialog (same layer, scrim and no
      // elevation), anchored to the bottom with the xl sheet radius.
      bottomSheetTheme: BottomSheetThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        modalBackgroundColor: scheme.surfaceContainerHigh,
        modalBarrierColor: scheme.scrim.withValues(alpha: 0.32),
        elevation: AppElevation.level0,
        modalElevation: AppElevation.level0,
        showDragHandle: true,
        dragHandleColor: scheme.onSurfaceVariant,
        constraints: const BoxConstraints(maxWidth: AppSizes.formMaxWidth),
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.vertical(
            top: Radius.circular(AppRadius.xl),
          ),
        ),
      ),
      dialogTheme: DialogThemeData(
        backgroundColor: scheme.surfaceContainerHigh,
        // M3 scrim opacity (32%): the page stays legible behind the dialog.
        barrierColor: scheme.scrim.withValues(alpha: 0.32),
        elevation: AppElevation.level0,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.lg)),
        ),
        titleTextStyle: text.headlineSmall,
        contentTextStyle: text.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      popupMenuTheme: PopupMenuThemeData(
        color: scheme.surfaceContainerHigh,
        elevation: AppElevation.level2,
        shape: const RoundedRectangleBorder(
          borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
        ),
        textStyle: text.bodyLarge,
      ),
      dividerTheme: DividerThemeData(
        color: scheme.outlineVariant,
        thickness: AppSizes.hairline,
        space: AppSizes.hairline,
      ),
      listTileTheme: ListTileThemeData(
        minTileHeight: AppSizes.rowMinHeight,
        contentPadding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
        titleTextStyle: text.titleMedium,
        subtitleTextStyle: text.bodyMedium?.copyWith(
          color: scheme.onSurfaceVariant,
        ),
      ),
      progressIndicatorTheme: ProgressIndicatorThemeData(
        color: scheme.primary,
        linearTrackColor: scheme.surfaceContainerHighest,
      ),
      tooltipTheme: TooltipThemeData(
        decoration: BoxDecoration(
          color: scheme.inverseSurface,
          borderRadius: const BorderRadius.all(Radius.circular(AppRadius.sm)),
        ),
        textStyle: text.bodySmall?.copyWith(color: scheme.onInverseSurface),
      ),
      textSelectionTheme: TextSelectionThemeData(
        cursorColor: scheme.primary,
        selectionColor: scheme.primaryContainer,
        selectionHandleColor: scheme.primary,
      ),
    );
  }
}

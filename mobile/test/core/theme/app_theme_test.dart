import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_palette.dart';
import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/app_theme.dart';
import 'package:voxa/core/theme/app_typography.dart';
import 'package:voxa/core/theme/status_colors.dart';

void main() {
  for (final (name, theme, scheme, status) in [
    ('light', AppTheme.light, AppPalette.light, StatusColors.light),
    ('dark', AppTheme.dark, AppPalette.dark, StatusColors.dark),
  ]) {
    group('$name theme', () {
      test('outlined fields with the shared corner radius', () {
        final border = theme.inputDecorationTheme.border;

        expect(border, isA<OutlineInputBorder>());
        expect(
          (border! as OutlineInputBorder).borderRadius,
          BorderRadius.circular(AppSpacing.cornerRadius),
        );
      });

      test('uses the palette and carries StatusColors and AppMotion', () {
        expect(theme.colorScheme, scheme);
        expect(theme.scaffoldBackgroundColor, scheme.surface);
        expect(theme.extension<StatusColors>(), status);
        expect(theme.extension<AppMotion>(), AppMotion.tokens);
      });

      test('serif for display and headline roles, sans for the rest', () {
        final t = theme.textTheme;
        for (final style in [
          t.displayLarge,
          t.displayMedium,
          t.displaySmall,
          t.headlineLarge,
          t.headlineMedium,
          t.headlineSmall,
        ]) {
          expect(style?.fontFamily, AppTypography.serif);
        }
        for (final style in [
          t.titleLarge,
          t.titleMedium,
          t.titleSmall,
          t.bodyLarge,
          t.bodyMedium,
          t.bodySmall,
          t.labelLarge,
          t.labelMedium,
          t.labelSmall,
        ]) {
          expect(style?.fontFamily, AppTypography.sans);
          expect(style?.color, scheme.onSurface);
        }
      });

      test('buttons: md radius, 48dp tall', () {
        final style = theme.filledButtonTheme.style!;
        expect(
          style.shape?.resolve({}),
          const RoundedRectangleBorder(
            borderRadius: BorderRadius.all(Radius.circular(AppRadius.md)),
          ),
        );
        expect(style.minimumSize?.resolve({})?.height, AppSizes.buttonHeight);
      });

      test('dialogs: tone instead of shadow, serif title', () {
        expect(theme.dialogTheme.elevation, 0);
        expect(theme.dialogTheme.backgroundColor, scheme.surfaceContainerHigh);
        expect(
          theme.dialogTheme.titleTextStyle?.fontFamily,
          AppTypography.serif,
        );
      });

      test('page transitions honor reduced motion on every platform', () {
        for (final platform in TargetPlatform.values) {
          expect(
            theme.pageTransitionsTheme.builders[platform],
            isA<AppPageTransitionsBuilder>(),
          );
        }
      });
    });
  }

  test('status colors interpolate', () {
    final mid = StatusColors.light.lerp(StatusColors.dark, 0.5);
    expect(
      mid.success.color,
      Color.lerp(
        StatusColors.light.success.color,
        StatusColors.dark.success.color,
        0.5,
      ),
    );
  });

  test('motion tokens match M3 durations', () {
    expect(AppMotion.tokens.short, Durations.short3);
    expect(AppMotion.tokens.medium, Durations.medium1);
    expect(AppMotion.tokens.long, Durations.medium4);
  });

  testWidgets(
    'reduced motion: Android remove-animations and iOS reduce-motion',
    (tester) async {
      final results = <bool>[];
      for (final data in const [
        MediaQueryData(),
        MediaQueryData(disableAnimations: true),
        MediaQueryData(reduceMotion: true),
      ]) {
        await tester.pumpWidget(
          MediaQuery(
            data: data,
            child: Builder(
              builder: (context) {
                results.add(AppMotion.reduced(context));
                expect(
                  AppMotion.resolve(context, AppMotion.tokens.medium),
                  AppMotion.reduced(context)
                      ? Duration.zero
                      : AppMotion.tokens.medium,
                );
                return const SizedBox();
              },
            ),
          ),
        );
      }
      expect(results, [false, true, true]);
    },
  );

  test('width classes follow the window size class breakpoints', () {
    expect(WidthClass.of(599), WidthClass.compact);
    expect(WidthClass.of(600), WidthClass.medium);
    expect(WidthClass.of(839), WidthClass.medium);
    expect(WidthClass.of(840), WidthClass.expanded);
  });
}

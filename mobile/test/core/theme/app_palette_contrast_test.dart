import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_palette.dart';
import 'package:voxa/core/theme/status_colors.dart';
import 'package:voxa/core/theme/toast_colors.dart';

/// WCAG 2.x contrast ratio.
double contrast(Color a, Color b) {
  final la = a.computeLuminance();
  final lb = b.computeLuminance();
  final hi = la > lb ? la : lb;
  final lo = la > lb ? lb : la;
  return (hi + 0.05) / (lo + 0.05);
}

void main() {
  const text = 4.5; // WCAG 1.4.3 AA, normal text
  const nonText = 3.0; // WCAG 1.4.11, icons and field borders

  for (final (name, s, status) in [
    ('light', AppPalette.light, StatusColors.light),
    ('dark', AppPalette.dark, StatusColors.dark),
  ]) {
    group('$name palette meets AA', () {
      final surfaces = {
        'surface': s.surface,
        'surfaceContainerLowest': s.surfaceContainerLowest,
        'surfaceContainerLow': s.surfaceContainerLow,
        'surfaceContainer': s.surfaceContainer,
        'surfaceContainerHigh': s.surfaceContainerHigh,
        'surfaceContainerHighest': s.surfaceContainerHighest,
      };

      for (final MapEntry(key: surfaceName, value: surface)
          in surfaces.entries) {
        test('ink, muted ink, accent and error text on $surfaceName', () {
          expect(contrast(s.onSurface, surface), greaterThanOrEqualTo(text));
          expect(
            contrast(s.onSurfaceVariant, surface),
            greaterThanOrEqualTo(text),
          );
          expect(contrast(s.primary, surface), greaterThanOrEqualTo(text));
          expect(contrast(s.error, surface), greaterThanOrEqualTo(text));
        });

        test('field border is visible on $surfaceName', () {
          expect(contrast(s.outline, surface), greaterThanOrEqualTo(nonText));
        });
      }

      test('stream countdown (disabled Retry) uses muted ink, which passes; '
          'the 38% disabled ink it replaced does not', () {
        for (final surface in surfaces.values) {
          expect(
            contrast(s.onSurfaceVariant, surface),
            greaterThanOrEqualTo(text),
          );
        }
        final disabled = Color.alphaBlend(
          s.onSurface.withValues(alpha: 0.38),
          s.surface,
        );
        expect(contrast(disabled, s.surface), lessThan(text));
      });

      test('destructive confirm verb: a solid fill with readable text', () {
        final (fill, ink) = name == 'dark'
            ? (s.errorContainer, s.onErrorContainer)
            : (s.error, s.onError);
        expect(contrast(ink, fill), greaterThanOrEqualTo(text));
        // Dark: the fill is the deep container, not the pale error role.
        if (name == 'dark') {
          expect(fill.computeLuminance(), lessThan(s.error.computeLuminance()));
        }
      });

      test('text on filled roles', () {
        expect(contrast(s.onPrimary, s.primary), greaterThanOrEqualTo(text));
        expect(
          contrast(s.onPrimaryContainer, s.primaryContainer),
          greaterThanOrEqualTo(text),
        );
        expect(
          contrast(s.onSecondaryContainer, s.secondaryContainer),
          greaterThanOrEqualTo(text),
        );
        expect(contrast(s.onError, s.error), greaterThanOrEqualTo(text));
        expect(
          contrast(s.onErrorContainer, s.errorContainer),
          greaterThanOrEqualTo(text),
        );
        expect(
          contrast(s.onInverseSurface, s.inverseSurface),
          greaterThanOrEqualTo(text),
        );
      });

      test('the FAB and filled buttons stand out from the page', () {
        expect(contrast(s.primary, s.surface), greaterThanOrEqualTo(nonText));
        expect(contrast(s.error, s.surface), greaterThanOrEqualTo(nonText));
      });

      for (final (toneName, tone) in [
        ('success', status.success),
        ('info', status.info),
        ('warning', status.warning),
        ('danger', status.danger),
      ]) {
        test('$toneName status: toast text, icon and filled use', () {
          expect(
            contrast(tone.onContainer, tone.container),
            greaterThanOrEqualTo(text),
          );
          expect(
            contrast(tone.color, tone.container),
            greaterThanOrEqualTo(nonText),
          );
          expect(
            contrast(tone.onColor, tone.color),
            greaterThanOrEqualTo(text),
          );
          expect(contrast(tone.color, s.surface), greaterThanOrEqualTo(text));
        });
      }
    });
  }

  for (final (name, toast) in [
    ('light', ToastColors.light),
    ('dark', ToastColors.dark),
  ]) {
    for (final (surfaceName, surface) in [
      ('ink surface', toast.surface),
      ('error surface', toast.errorSurface),
    ]) {
      test('$name toast meets AA on the $surfaceName', () {
        expect(contrast(toast.onSurface, surface), greaterThanOrEqualTo(text));
        expect(contrast(toast.action, surface), greaterThanOrEqualTo(text));
        for (final icon in [
          toast.success,
          toast.info,
          toast.warning,
          toast.error,
        ]) {
          expect(contrast(icon, surface), greaterThanOrEqualTo(nonText));
        }
      });
    }
  }

  test('danger mirrors the scheme error roles', () {
    expect(StatusColors.light.danger.color, AppPalette.light.error);
    expect(StatusColors.dark.danger.color, AppPalette.dark.error);
    expect(
      StatusColors.light.danger.container,
      AppPalette.light.errorContainer,
    );
    expect(StatusColors.dark.danger.container, AppPalette.dark.errorContainer);
  });
}

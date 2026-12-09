import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_theme.dart';
import 'package:voxa/widgets/app_button.dart';

import '../helpers/widget_harness.dart';

void main() {
  for (final (scale, expected) in [
    (1.0, AppSizes.iconSm),
    (1.3, AppSizes.iconSm * 1.3),
    (2.0, AppSizes.iconMaxScaled),
  ]) {
    testWidgets('the icon follows the text scale at x$scale', (tester) async {
      await pumpThemed(
        tester,
        Center(
          child: AppButton.secondary(
            label: 'Retry',
            icon: Icons.refresh_outlined,
            onPressed: () {},
          ),
        ),
        textScale: scale,
      );
      expect(
        tester.getSize(find.byIcon(Icons.refresh_outlined)).width,
        closeTo(expected, 0.01),
      );
    });
  }

  testWidgets('each variant maps to its Material button and color role', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      Column(
        children: [
          AppButton.primary(label: 'New chat', onPressed: () {}),
          AppButton.secondary(label: 'Retry', onPressed: () {}),
          AppButton.tertiary(label: 'Cancel', onPressed: () {}),
          AppButton.destructive(label: 'Delete', onPressed: () {}),
          AppButton.destructiveOutlined(label: 'Remove', onPressed: () {}),
        ],
      ),
    );
    final scheme = AppTheme.light.colorScheme;
    final remove = tester.widget<OutlinedButton>(
      find.widgetWithText(OutlinedButton, 'Remove'),
    );
    expect(remove.style?.foregroundColor?.resolve({}), scheme.error);
    expect(remove.style?.side?.resolve({})?.color, scheme.error);

    expect(find.widgetWithText(FilledButton, 'New chat'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);
    expect(find.widgetWithText(TextButton, 'Cancel'), findsOneWidget);
    final delete = tester.widget<FilledButton>(
      find.widgetWithText(FilledButton, 'Delete'),
    );
    expect(delete.style?.backgroundColor?.resolve({}), scheme.error);
    expect(delete.style?.foregroundColor?.resolve({}), scheme.onError);
  });

  testWidgets('a tap calls onPressed; null disables the button', (
    tester,
  ) async {
    var taps = 0;
    await pumpThemed(
      tester,
      Column(
        children: [
          AppButton.primary(label: 'Go', onPressed: () => taps++),
          const AppButton.primary(label: 'Off', onPressed: null),
        ],
      ),
    );

    await tester.tap(find.text('Go'));
    await tester.tap(find.text('Off'));

    expect(taps, 1);
  });

  for (final variant in AppButtonVariant.values) {
    testWidgets('$variant loading keeps width and colors, ignores taps', (
      tester,
    ) async {
      var taps = 0;
      Widget button(bool loading) => Center(
        child: AppButton(
          label: 'Create account',
          variant: variant,
          loading: loading,
          onPressed: () => taps++,
        ),
      );
      await pumpThemed(tester, button(false));
      final idleSize = tester.getSize(find.byType(AppButton));

      await pumpThemed(tester, button(true));
      await tester.pump();

      expect(tester.getSize(find.byType(AppButton)), idleSize);
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await tester.tap(find.byType(AppButton), warnIfMissed: false);
      expect(taps, 0);
      // Still reads as the action, with its progress.
      expect(
        tester.getSemantics(find.byType(AppButton)),
        isSemantics(
          label: 'Create account',
          value: AppButton.loadingValue,
          isButton: true,
        ),
      );
    });
  }

  testWidgets('destructive loading keeps the error color', (tester) async {
    await pumpThemed(
      tester,
      AppButton.destructive(label: 'Delete', loading: true, onPressed: () {}),
    );
    final button = tester.widget<FilledButton>(find.byType(FilledButton));

    expect(
      button.style?.backgroundColor?.resolve({WidgetState.disabled}),
      AppTheme.light.colorScheme.error,
    );
  });

  testWidgets('the loading spinner always shows a full track ring', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      AppButton.primary(label: 'Delete', onPressed: () {}, loading: true),
    );

    final spinner = tester.widget<CircularProgressIndicator>(
      find.byType(CircularProgressIndicator),
    );
    final onPrimary = AppTheme.light.colorScheme.onPrimary;
    expect(spinner.color, onPrimary);
    expect(spinner.strokeWidth, AppSizes.spinnerStroke);
    expect(
      spinner.backgroundColor,
      onPrimary.withValues(alpha: AppSizes.spinnerTrackOpacity),
    );
    expect(
      tester.getSize(find.byType(CircularProgressIndicator)),
      const Size.square(AppSizes.spinner),
    );
  });

  testWidgets('icon button: 48dp target, tooltip is its label', (tester) async {
    await pumpThemed(
      tester,
      Center(
        child: AppIconButton(
          icon: Icons.more_vert_outlined,
          tooltip: 'More options',
          onPressed: () {},
        ),
      ),
    );
    final size = tester.getSize(find.byType(IconButton));

    expect(size.width, greaterThanOrEqualTo(AppSizes.minTouchTarget));
    expect(size.height, greaterThanOrEqualTo(AppSizes.minTouchTarget));
    expect(find.byTooltip('More options'), findsOneWidget);
    await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    await expectLater(tester, meetsGuideline(labeledTapTargetGuideline));
  });

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      testWidgets('buttons fit at $size, text x$scale', (tester) async {
        useWindow(tester, size);
        await pumpThemed(
          tester,
          SingleChildScrollView(
            child: Wrap(
              children: [
                AppButton.primary(
                  label: longTitle,
                  icon: Icons.add,
                  onPressed: () {},
                ),
                AppButton.secondary(label: longWord, onPressed: () {}),
                AppButton.destructive(label: 'Delete', onPressed: () {}),
                AppButton.tertiary(label: 'Cancel', onPressed: () {}),
              ],
            ),
          ),
          textScale: scale,
        );

        expect(tester.takeException(), isNull);
      });
    }
  }
}

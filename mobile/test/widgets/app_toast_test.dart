import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/app_palette.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/toast_colors.dart';
import 'package:voxa/widgets/app_toast.dart';

import '../helpers/widget_harness.dart';

/// A button that fires [onTap] with a context below the app's overlay.
class _Trigger extends StatelessWidget {
  const _Trigger(this.onTap);

  final void Function(BuildContext context) onTap;

  @override
  Widget build(BuildContext context) => Center(
    child: TextButton(onPressed: () => onTap(context), child: const Text('go')),
  );
}

Future<void> _fire(
  WidgetTester tester,
  void Function(BuildContext context) show, {
  double textScale = 1.0,
  bool reduceMotion = false,
  bool dark = false,
}) async {
  await pumpThemed(
    tester,
    _Trigger(show),
    textScale: textScale,
    reduceMotion: reduceMotion,
    dark: dark,
  );
  await tester.tap(find.text('go'));
  await tester.pump();
  await tester.pump(AppMotion.tokens.medium);
}

void main() {
  testWidgets('shows at the top, below the safe area', (tester) async {
    tester.view.padding = const FakeViewPadding(top: 96);
    addTearDown(tester.view.resetPadding);

    await _fire(tester, (c) => AppToast.success(c, 'Conversation renamed'));

    final top = tester.getTopLeft(find.byType(ToastCard)).dy;
    final safeTop = 96 / tester.view.devicePixelRatio;
    expect(top, safeTop + AppSpacing.sm);
  });

  for (final dark in [false, true]) {
    final colors = dark ? ToastColors.dark : ToastColors.light;
    testWidgets(
      'one ink surface; status by icon color; error tinted (${dark ? 'dark' : 'light'})',
      (tester) async {
        for (final kind in ToastKind.values) {
          await _fire(
            tester,
            (c) => AppToast.show(c, kind, 'Message $kind'),
            dark: dark,
          );
          final material = tester.widget<Material>(
            find
                .descendant(
                  of: find.byType(ToastCard),
                  matching: find.byType(Material),
                )
                .first,
          );
          expect(
            material.color,
            kind == ToastKind.error ? colors.errorSurface : colors.surface,
          );
          final icon = tester.widget<Icon>(
            find.byIcon(ToastCard.iconFor(kind)),
          );
          expect(icon.color, ToastCard.iconColorFor(colors, kind));
          final text = tester.widget<Text>(find.text('Message $kind'));
          expect(text.style?.color, colors.onSurface);
          AppToast.dismissAll();
          await tester.pump();
        }
      },
    );
  }

  test('the ink surface is the inverse surface of each theme', () {
    expect(ToastColors.light.surface, AppPalette.light.inverseSurface);
    expect(ToastColors.dark.surface, AppPalette.dark.inverseSurface);
    expect(ToastColors.light.onSurface, AppPalette.light.onInverseSurface);
    expect(ToastColors.dark.onSurface, AppPalette.dark.onInverseSurface);
  });

  testWidgets('same height with or without an action', (tester) async {
    await _fire(tester, (c) => AppToast.info(c, 'Saved'));
    final plain = tester.getSize(find.byType(ToastCard)).height;
    AppToast.dismissAll();
    await tester.pump();

    await _fire(
      tester,
      (c) => AppToast.error(c, 'Failed', action: ToastAction('Retry', () {})),
    );
    final withAction = tester.getSize(find.byType(ToastCard)).height;

    expect(plain, AppSizes.toastMinHeight);
    expect(withAction, plain);
    // The action keeps a full touch target inside the card.
    expect(
      tester
          .getSize(
            find.descendant(
              of: find.byType(ToastCard),
              matching: find.byType(TextButton),
            ),
          )
          .height,
      greaterThanOrEqualTo(AppSizes.minTouchTarget),
    );
  });

  testWidgets('large text: the action moves under the message', (tester) async {
    const message =
        'Microphone access is off for Voxa. Turn it on in Settings to use '
        'voice input.';
    for (final scale in [1.0, 2.0]) {
      await _fire(
        tester,
        (c) => AppToast.info(
          c,
          message,
          action: ToastAction('Open settings', () {}),
        ),
        textScale: scale,
      );
      final text = tester.getRect(find.text(message));
      final action = tester.getRect(find.text('Open settings'));
      if (scale == 1.0) {
        expect(action.left, greaterThan(text.right), reason: 'beside');
      } else {
        expect(action.top, greaterThanOrEqualTo(text.bottom), reason: 'under');
        // The message keeps most of the card's width (no word-per-line).
        final card = tester.getRect(find.byType(ToastCard));
        expect(text.width, greaterThan(card.width * 0.6));
      }
      expect(tester.takeException(), isNull);
      AppToast.dismissAll();
      await tester.pump();
    }
  });

  testWidgets('auto-dismisses after 4s without an action', (tester) async {
    await _fire(tester, (c) => AppToast.info(c, 'Conversation renamed'));

    await tester.pump(const Duration(milliseconds: 3500));
    expect(find.text('Conversation renamed'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(AppMotion.tokens.medium);
    expect(find.text('Conversation renamed'), findsNothing);
  });

  testWidgets('stays 7s with an action; the action runs and closes it', (
    tester,
  ) async {
    var retried = 0;
    await _fire(
      tester,
      (c) => AppToast.error(
        c,
        "Couldn't delete",
        action: ToastAction('Retry', () => retried++),
      ),
    );

    await tester.pump(const Duration(seconds: 5));
    expect(find.text("Couldn't delete"), findsOneWidget);

    await tester.tap(find.text('Retry'));
    await tester.pump();
    expect(retried, 1);
    expect(find.text("Couldn't delete"), findsNothing);
  });

  testWidgets('one at a time: a new toast replaces the current one', (
    tester,
  ) async {
    var n = 0;
    await pumpThemed(tester, _Trigger((c) => AppToast.info(c, 'Toast ${n++}')));

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('go'));
      await tester.pump();
    }

    expect(find.text('Toast 0'), findsNothing);
    expect(find.text('Toast 1'), findsNothing);
    expect(find.text('Toast 2'), findsOneWidget);
    expect(find.byType(ToastCard), findsOneWidget);
  });

  testWidgets('the replacing toast gets its own full time', (tester) async {
    var n = 0;
    await pumpThemed(tester, _Trigger((c) => AppToast.info(c, 'Toast ${n++}')));
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));

    expect(find.text('Toast 1'), findsOneWidget);
    await tester.pump(const Duration(seconds: 2));
    await tester.pumpAndSettle();
    expect(find.byType(ToastCard), findsNothing);
  });

  testWidgets('swipe up dismisses', (tester) async {
    await _fire(tester, (c) => AppToast.success(c, 'Saved'));

    await tester.fling(find.byType(ToastCard), const Offset(0, -300), 1000);
    await tester.pumpAndSettle();

    expect(find.byType(ToastCard), findsNothing);
  });

  testWidgets('is announced: errors assertive, others polite', (tester) async {
    final announcements = <Map<Object?, Object?>>[];
    tester.binding.defaultBinaryMessenger.setMockDecodedMessageHandler<Object?>(
      SystemChannels.accessibility,
      (message) async {
        announcements.add(message! as Map<Object?, Object?>);
        return null;
      },
    );
    addTearDown(
      () => tester.binding.defaultBinaryMessenger
          .setMockDecodedMessageHandler<Object?>(
            SystemChannels.accessibility,
            null,
          ),
    );

    await _fire(tester, (c) {
      AppToast.success(c, 'Saved');
      AppToast.error(c, 'Failed');
    });

    final data = [
      for (final a in announcements)
        if (a['type'] == 'announce') a['data']! as Map<Object?, Object?>,
    ];
    expect(data.map((d) => d['message']), ['Saved', 'Failed']);
    // Assertive is sent as 1; polite is the default and is left out.
    expect(data.map((d) => d['assertiveness'] ?? 0), [0, 1]);
  });

  testWidgets('reduced motion: fully visible on the first frame', (
    tester,
  ) async {
    await pumpThemed(
      tester,
      _Trigger((c) => AppToast.success(c, 'Saved')),
      reduceMotion: true,
    );
    await tester.tap(find.text('go'));
    await tester.pump();
    await tester.pump();

    final fade = tester.widget<FadeTransition>(
      find
          .ancestor(
            of: find.byType(ToastCard),
            matching: find.byType(FadeTransition),
          )
          .first,
    );
    expect(fade.opacity.value, 1);
  });

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      for (final dark in [false, true]) {
        testWidgets('fits at $size, text x$scale, ${dark ? 'dark' : 'light'}', (
          tester,
        ) async {
          useWindow(tester, size);
          await _fire(
            tester,
            (c) {
              AppToast.info(c, longWord);
              AppToast.error(c, longTitle, action: ToastAction('Retry', () {}));
            },
            textScale: scale,
            dark: dark,
          );

          expect(tester.takeException(), isNull);
          // The second replaced the first: one toast, still no overflow.
          expect(find.byType(ToastCard), findsOneWidget);
        });
      }
    }
  }
}

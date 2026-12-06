import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/status_colors.dart';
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

  testWidgets('each kind takes its status colors and icon', (tester) async {
    for (final kind in ToastKind.values) {
      await _fire(tester, (c) => AppToast.show(c, kind, 'Message $kind'));
      final status = StatusColors.light;
      final tone = switch (kind) {
        ToastKind.success => status.success,
        ToastKind.info => status.info,
        ToastKind.warning => status.warning,
        ToastKind.error => status.danger,
      };
      final material = tester.widget<Material>(
        find
            .descendant(
              of: find.byType(ToastCard),
              matching: find.byType(Material),
            )
            .first,
      );
      expect(material.color, tone.container);
      expect(find.byIcon(ToastCard.iconFor(kind)), findsOneWidget);
      AppToast.dismissAll();
      await tester.pump();
    }
  });

  testWidgets('auto-dismisses after 4s without an action', (tester) async {
    await _fire(tester, (c) => AppToast.info(c, 'Chat arrives soon'));

    await tester.pump(const Duration(milliseconds: 3500));
    expect(find.text('Chat arrives soon'), findsOneWidget);

    await tester.pump(const Duration(milliseconds: 600));
    await tester.pump(AppMotion.tokens.medium);
    expect(find.text('Chat arrives soon'), findsNothing);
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

  testWidgets('at most two visible: a third removes the oldest', (
    tester,
  ) async {
    var n = 0;
    await pumpThemed(tester, _Trigger((c) => AppToast.info(c, 'Toast ${n++}')));

    for (var i = 0; i < 3; i++) {
      await tester.tap(find.text('go'));
      await tester.pump();
    }

    expect(find.text('Toast 0'), findsNothing);
    expect(find.text('Toast 1'), findsOneWidget);
    expect(find.text('Toast 2'), findsOneWidget);
    expect(find.byType(ToastCard), findsNWidgets(2));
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
              AppToast.error(c, longTitle, action: ToastAction('Retry', () {}));
              AppToast.info(c, longWord);
            },
            textScale: scale,
            dark: dark,
          );

          expect(tester.takeException(), isNull);
          expect(find.byType(ToastCard), findsNWidgets(2));
        });
      }
    }
  }
}

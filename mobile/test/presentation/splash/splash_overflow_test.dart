import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/presentation/screens/splash_screen.dart';
import 'package:voxa/presentation/splash/splash_stage.dart';
import 'package:voxa/presentation/splash/splash_timeline.dart';
import 'package:voxa/widgets/state_view.dart';

import '../../helpers/widget_harness.dart';

/// Spec 012 AC19, AC29: the splash at 320 and 1280 dp, text 1.0 and 2.0,
/// light and dark, at t=0, mid-waveform, the end, and the error state.
void main() {
  final states = <String, (double, bool)>{
    'dot (0 ms)': (0, false),
    'waveform (720 ms)': (0.3, false),
    'stroke (1560 ms)': (0.65, false),
    'end (2400 ms)': (1, false),
    'error': (1, true),
  };

  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      for (final dark in [false, true]) {
        for (final MapEntry(key: name, value: (t, error)) in states.entries) {
          testWidgets('splash $name fits ${size.width.toInt()}dp @${scale}x '
              '${dark ? 'dark' : 'light'}', (tester) async {
            useWindow(tester, size);
            await pumpThemed(
              tester,
              SplashLayout(
                progress: AlwaysStoppedAnimation(t),
                mode: SplashMode.full,
                error: error
                    ? StateView.error(
                        title: SplashScreen.errorTitle,
                        message: SplashScreen.networkMessage,
                        onAction: () {},
                      )
                    : null,
              ),
              textScale: scale,
              dark: dark,
              wrapInScaffold: false,
            );
            await tester.pump(const Duration(milliseconds: 300));
            expect(tester.takeException(), isNull);

            // The wordmark always fits its width (scaled down if needed),
            // and the waveform (143dp) fits inside the stage.
            final stage = tester.getRect(find.byType(SplashStage));
            final wordmark = tester.getRect(find.byType(FittedBox));
            expect(wordmark.width, lessThanOrEqualTo(stage.width));
            expect(SplashTimeline.waveWidth, lessThanOrEqualTo(stage.width));
            expect(stage.left, greaterThanOrEqualTo(0));
            expect(stage.right, lessThanOrEqualTo(size.width));
            if (!error) {
              // Not in a SafeArea: the stage is on the window's center.
              expect(stage.center.dy, closeTo(size.height / 2, 0.01));
              expect(stage.center.dx, closeTo(size.width / 2, 0.01));
            }
          });
        }
      }
    }
  }

  testWidgets('2.0x text at 320dp: the stroke uses the fitted wordmark '
      'width', (tester) async {
    useWindow(tester, const Size(320, 640));
    await pumpThemed(
      tester,
      const SplashLayout(
        progress: AlwaysStoppedAnimation(0.65),
        mode: SplashMode.full,
      ),
      textScale: 2,
      wrapInScaffold: false,
    );
    final painter =
        tester
                .widget<CustomPaint>(
                  find.byWidgetPredicate(
                    (w) =>
                        w is CustomPaint &&
                        w.foregroundPainter is SplashPainter,
                  ),
                )
                .foregroundPainter!
            as SplashPainter;
    final fitted = tester.getSize(find.byType(FittedBox)).width;
    expect(painter.geometry.wordmarkWidth, fitted);
    final extent = painter.frame.strokeExtent(painter.geometry.wordmarkWidth);
    expect(extent.right - extent.left, closeTo(fitted, 0.01));
  });
}

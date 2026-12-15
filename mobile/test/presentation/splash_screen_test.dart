import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/theme/app_palette.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/presentation/providers/splash_gate.dart';
import 'package:voxa/presentation/screens/splash_screen.dart';
import 'package:voxa/presentation/splash/splash_stage.dart';
import 'package:voxa/widgets/state_view.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

const _networkError = NetworkException(
  message: ErrorInterceptor.networkMessage,
);

Finder get _retry => find.text(StateView.retryLabel);
Finder get _login => find.widgetWithText(FilledButton, 'Log in');
Finder get _splash => find.byType(SplashScreen);
Finder get _revealClip => find.byWidgetPredicate(
  (w) => w is ClipRect && w.clipper is SplashRevealClipper,
);
Finder get _painter => find.byWidgetPredicate(
  (w) => w is CustomPaint && w.foregroundPainter is SplashPainter,
);

SplashPainter _painterOf(WidgetTester tester) =>
    tester.widget<CustomPaint>(_painter).foregroundPainter! as SplashPainter;

SplashRevealClipper _clipperOf(WidgetTester tester) =>
    tester.widget<ClipRect>(_revealClip).clipper! as SplashRevealClipper;

/// Colors are compared as ARGB (painter colors are computed with alpha).
int _argb(Object? paint) => (paint! as Paint).color.toARGB32();

/// Advances the fake clock in frames, as a device would (16 ms steps).
Future<void> _advance(WidgetTester tester, int ms) async {
  const frame = 16;
  for (var left = ms; left > 0; left -= frame) {
    await tester.pump(Duration(milliseconds: left < frame ? left : frame));
  }
}

/// The calls the splash painter makes for its current frame.
List<RecordedInvocation> _drawCalls(WidgetTester tester) {
  final canvas = TestRecordingCanvas();
  final box = tester.renderObject<RenderBox>(_painter);
  _painterOf(tester).paint(canvas, box.size);
  return canvas.invocations
      .where((call) => '${call.invocation.memberName}'.contains('draw'))
      .toList();
}

Iterable<RecordedInvocation> _named(
  List<RecordedInvocation> calls,
  Symbol name,
) => calls.where((call) => call.invocation.memberName == name);

/// A splash app whose session check never finishes (ready late).
Future<AppHarness> _pumpHolding(WidgetTester tester) async {
  final app = AppHarness(health: FakeHealthRepo());
  await app.pump(tester, throughSplash: false);
  return app;
}

void main() {
  test('error texts are written for users, not developers', () {
    expect(SplashScreen.errorTitle, "Couldn't connect to Voxa");
    expect(
      ErrorInterceptor.networkMessage,
      "Can't connect. Check your internet connection and try again.",
    );
    expect(ErrorInterceptor.networkMessage, isNot(contains('backend')));
  });

  testWidgets('ready late: the finished wordmark holds, with no spinner and '
      'no "Connecting…", until the check is done', (tester) async {
    final app = await _pumpHolding(tester);
    await _advance(tester, 3000);

    expect(find.text('Voxa'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Connecting…'), findsNothing);
    expect(_clipperOf(tester).reveal, 1);
    expect(_login, findsNothing);
    expect(app.container.read(splashReleasedProvider), isTrue);

    app.health.calls.single.complete(FakeHealthRepo.healthy);
    await _advance(tester, 50);
    // Hands off at ready: Login is on its way in at once.
    expect(_login, findsOneWidget);
    await AppHarness.settle(tester);
    expect(_splash, findsNothing);
  });

  testWidgets('ready early: the animation finishes before the hand-off', (
    tester,
  ) async {
    final app = AppHarness();
    await app.pump(tester, throughSplash: false);
    await _advance(tester, 2300);

    // Ready long ago, but the animation is still playing.
    expect(app.container.read(splashReleasedProvider), isFalse);
    expect(_login, findsNothing);
    expect(_splash, findsOneWidget);

    await _advance(tester, 150);
    await AppHarness.settle(tester);
    expect(_login, findsOneWidget);
    expect(_splash, findsNothing);
  });

  testWidgets('health failure: readable error + Retry, no auto-retry', (
    tester,
  ) async {
    final app = AppHarness(health: FakeHealthRepo());
    await app.pump(tester);

    app.health.calls.single.completeError(_networkError);
    await AppHarness.settle(tester);

    expect(find.text(SplashScreen.errorTitle), findsOneWidget);
    // The body does not repeat the title's "can't connect".
    expect(find.text(SplashScreen.networkMessage), findsOneWidget);
    expect(find.byType(StateView), findsOneWidget);
    expect(_retry, findsOneWidget);
    expect(find.text('Voxa'), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(app.health.calls, hasLength(1));
    expect(_retry, findsOneWidget);
  });

  testWidgets('error before the end: fast-forwards (no 2400 ms wait), then '
      'shows the error under the wordmark, which slides up', (tester) async {
    final app = await _pumpHolding(tester);
    await _advance(tester, 500);
    final centered = tester.getCenter(find.byType(SplashStage));

    app.health.calls.single.completeError(_networkError);
    await _advance(tester, 200);
    // 700 ms in: the animation already reached its end.
    expect(_clipperOf(tester).reveal, 1);
    expect(_drawCalls(tester), isEmpty);
    expect(find.text(SplashScreen.errorTitle), findsOneWidget);
    expect(_retry, findsOneWidget);

    await _advance(tester, 300);
    expect(
      tester.getCenter(find.byType(SplashStage)).dy,
      lessThan(centered.dy),
    );
    expect(tester.getCenter(find.byType(SplashStage)).dx, centered.dx);
  });

  testWidgets('Retry: no spinner row, the wordmark returns to center and the '
      'error goes; success then hands off at once', (tester) async {
    final app = AppHarness(health: FakeHealthRepo());
    await app.pump(tester);
    final centered = tester.getCenter(find.byType(SplashStage));
    app.health.calls.single.completeError(_networkError);
    await AppHarness.settle(tester);
    expect(
      tester.getCenter(find.byType(SplashStage)).dy,
      lessThan(centered.dy),
    );

    await tester.tap(_retry);
    await tester.pump();

    expect(app.health.calls, hasLength(2));
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text(SplashScreen.errorTitle), findsNothing);
    await _advance(tester, 300);
    expect(tester.getCenter(find.byType(SplashStage)), centered);

    app.health.calls.last.complete(FakeHealthRepo.healthy);
    await _advance(tester, 50);
    expect(_login, findsOneWidget);
    await AppHarness.settle(tester);
    expect(_splash, findsNothing);
  });

  testWidgets('never shows raw text for errors that are not AppException', (
    tester,
  ) async {
    final app = AppHarness(health: FakeHealthRepo());
    await app.pump(tester);

    app.health.calls.single.completeError(StateError('internal detail'));
    await AppHarness.settle(tester);

    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('internal detail'), findsNothing);
    expect(find.textContaining('StateError'), findsNothing);
  });

  testWidgets(
    'AC4.3: Retry that throws a non-AppException shows the error view, not a spinner',
    (tester) async {
      final app = AppHarness(health: FakeHealthRepo());
      await app.pump(tester);
      app.health.calls.single.completeError(_networkError);
      await AppHarness.settle(tester);

      await tester.tap(_retry);
      await tester.pump();
      app.health.calls.last.completeError(StateError('boom'));
      await AppHarness.settle(tester);

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text(SplashScreen.errorTitle), findsOneWidget);
      expect(
        find.text('Something went wrong. Please try again.'),
        findsOneWidget,
      );
      expect(_retry, findsOneWidget);
    },
  );

  testWidgets('healthy + no stored token: goes to Login', (tester) async {
    final app = AppHarness();
    await app.pump(tester);

    expect(_login, findsOneWidget);
    expect(app.remote.getCurrentUserCalls, 0);
  });

  testWidgets('healthy + stored token + /me OK: goes to Home', (tester) async {
    final app = AppHarness(
      storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
    );
    await app.pump(tester);

    expect(find.text('Conversations'), findsOneWidget);
    expect(app.remote.getCurrentUserCalls, 1);
  });

  testWidgets('/me network error: error + Retry, tokens kept', (tester) async {
    final app = AppHarness(
      storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
    );
    app.remote.onGetCurrentUser = () async => throw _networkError;
    await app.pump(tester);

    expect(find.text(SplashScreen.errorTitle), findsOneWidget);
    expect(_retry, findsOneWidget);
    expect(app.storage.refreshToken, 'R1');
    expect(app.storage.clearCount, 0);

    app.remote.onGetCurrentUser = null; // back online
    await tester.tap(_retry);
    await AppHarness.settle(tester);
    expect(find.text('Conversations'), findsOneWidget);
  });

  testWidgets('/me 401 that survived the interceptor: goes to Login', (
    tester,
  ) async {
    final app = AppHarness(
      storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
    );
    app.remote.onGetCurrentUser = () async => throw const ServerException(
      message: 'Your session has ended. Please log in again.',
      statusCode: 401,
      code: 'TOKEN_INVALID',
    );
    await app.pump(tester);

    expect(_login, findsOneWidget);
  });

  group('key frames (fake clock)', () {
    testWidgets('0 ms: the dot only, at the window center, on paper', (
      tester,
    ) async {
      await _pumpHolding(tester);
      final calls = _drawCalls(tester);
      final circles = _named(calls, #drawCircle).toList();
      expect(calls, hasLength(1));
      expect(circles, hasLength(1));
      final args = circles.single.invocation.positionalArguments;
      final box = tester.renderObject<RenderBox>(_painter);
      final center = box.localToGlobal(args[0] as Offset);
      final window = tester.view.physicalSize / tester.view.devicePixelRatio;
      expect(center.dx, closeTo(window.width / 2, 0.01));
      expect(center.dy, closeTo(window.height / 2, 0.01));
      expect(args[1], 8);
      expect(_argb(args[2]), AppPalette.light.primary.toARGB32());
      expect(_clipperOf(tester).reveal, 0);
      expect(
        tester.widget<Scaffold>(find.byType(Scaffold)).backgroundColor ??
            Theme.of(tester.element(_splash)).scaffoldBackgroundColor,
        AppPalette.light.surface,
      );
    });

    testWidgets('720 ms: 21 bars, no dot, text hidden', (tester) async {
      await _pumpHolding(tester);
      await _advance(tester, 720);
      final calls = _drawCalls(tester);
      final circles = _named(calls, #drawCircle);
      final lines = _named(calls, #drawLine);
      expect(circles.length + lines.length, 21);
      for (final circle in circles) {
        expect(circle.invocation.positionalArguments[1], lessThan(8));
      }
      expect(
        _painterOf(tester).frame.barHeights.toSet().length,
        greaterThan(4),
      );
      expect(_clipperOf(tester).reveal, 0);
    });

    testWidgets('1560 ms: bars shrinking, the stroke spans the wordmark', (
      tester,
    ) async {
      await _pumpHolding(tester);
      await _advance(tester, 1300);
      final at1300 = _painterOf(tester).frame.barHeights;
      await _advance(tester, 260);
      final frame = _painterOf(tester).frame;
      for (var i = 0; i < 21; i++) {
        expect(frame.barHeights[i], inExclusiveRange(0, at1300[i]));
      }
      final wordmark = tester.getSize(find.byType(FittedBox)).width;
      final stroke = _named(_drawCalls(tester), #drawLine).where(
        (call) =>
            (call.invocation.positionalArguments[2] as Paint).strokeWidth ==
                3 &&
            (call.invocation.positionalArguments[0] as Offset).dy ==
                (call.invocation.positionalArguments[1] as Offset).dy,
      );
      expect(stroke, hasLength(1));
      final from = stroke.single.invocation.positionalArguments[0] as Offset;
      final to = stroke.single.invocation.positionalArguments[1] as Offset;
      // Caps (1.5 each side) included, the stroke is the wordmark's width.
      expect(to.dx - from.dx + 3, closeTo(wordmark, 0.01));
    });

    testWidgets('2100 ms: the wordmark is being written', (tester) async {
      await _pumpHolding(tester);
      await _advance(tester, 2100);
      final reveal = _clipperOf(tester).reveal;
      expect(reveal, inExclusiveRange(0, 1));
      final size = tester.getSize(find.byType(Text).first);
      expect(_clipperOf(tester).getClip(size).right, lessThan(size.width));
    });

    testWidgets('2400 ms: the wordmark alone, nothing painted, onSurface', (
      tester,
    ) async {
      await _pumpHolding(tester);
      await _advance(tester, 2400);
      expect(_drawCalls(tester), isEmpty);
      expect(_clipperOf(tester).reveal, 1);
      final text = tester.widget<Text>(find.text('Voxa'));
      expect(text.style?.color, AppPalette.light.onSurface);
      // The ticker starts on the first frame, so it ends one frame later.
      await _advance(tester, 16);
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('dark: graphite paper, periwinkle dot', (tester) async {
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await _pumpHolding(tester);
      final circle = _named(_drawCalls(tester), #drawCircle).single;
      expect(
        _argb(circle.invocation.positionalArguments[2]),
        AppPalette.dark.primary.toARGB32(),
      );
      expect(
        Theme.of(tester.element(_splash)).colorScheme.surface,
        AppPalette.dark.surface,
      );
    });

    testWidgets('plays once, and unmounting leaves no ticker', (tester) async {
      await _pumpHolding(tester);
      await _advance(tester, 1000);
      expect(tester.binding.transientCallbackCount, greaterThan(0));
      await tester.pumpWidget(const SizedBox());
      expect(tester.binding.transientCallbackCount, 0);
    });

    testWidgets('no loop: after the end nothing animates', (tester) async {
      await _pumpHolding(tester);
      await _advance(tester, 2600);
      expect(tester.hasRunningAnimations, isFalse);
      await tester.pump(const Duration(seconds: 3));
      expect(_clipperOf(tester).reveal, 1);
      expect(_drawCalls(tester), isEmpty);
    });
  });

  group('tap', () {
    testWidgets('tap while animating jumps to the end, then the join rules '
        'apply (ready: hand-off)', (tester) async {
      final app = AppHarness();
      await app.pump(tester, throughSplash: false);
      await _advance(tester, 500);
      await tester.tapAt(const Offset(40, 40));
      await tester.pump();
      expect(_clipperOf(tester).reveal, 1);
      expect(app.container.read(splashReleasedProvider), isTrue);
      await AppHarness.settle(tester);
      expect(_login, findsOneWidget);
    });

    testWidgets('a tap never navigates: not ready, it only ends the '
        'animation', (tester) async {
      final app = await _pumpHolding(tester);
      await _advance(tester, 500);
      await tester.tapAt(const Offset(40, 40));
      await AppHarness.settle(tester);
      expect(_splash, findsOneWidget);
      expect(_login, findsNothing);
      expect(_clipperOf(tester).reveal, 1);

      // Tap after the end: nothing happens.
      await tester.tapAt(const Offset(40, 40));
      await AppHarness.settle(tester);
      expect(_splash, findsOneWidget);
      expect(app.health.calls, hasLength(1));

      app.health.calls.single.complete(FakeHealthRepo.healthy);
      await AppHarness.settle(tester);
      expect(_login, findsOneWidget);
    });
  });

  group('reduced motion', () {
    for (final (name, features) in [
      (
        'disableAnimations',
        const FakeAccessibilityFeatures(disableAnimations: true),
      ),
      ('reduceMotion', const FakeAccessibilityFeatures(reduceMotion: true)),
    ]) {
      testWidgets('$name: static wordmark, no painter, immediate hand-off', (
        tester,
      ) async {
        tester.platformDispatcher.accessibilityFeaturesTestValue = features;
        addTearDown(
          tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
        );
        final app = AppHarness();
        await app.pump(tester, throughSplash: false);

        expect(find.text('Voxa'), findsWidgets);
        expect(_painter, findsNothing);
        expect(_revealClip, findsNothing);
        await tester.pump();
        expect(app.container.read(splashReleasedProvider), isTrue);
        // The fade page transition (medium); no 2400 ms minimum.
        await _advance(tester, 300);
        expect(_login, findsOneWidget);
        expect(_splash, findsNothing);
      });
    }

    testWidgets('reduced: the error state still works', (tester) async {
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue,
      );
      final app = await _pumpHolding(tester);
      app.health.calls.single.completeError(_networkError);
      await tester.pump();
      await tester.pump();
      expect(find.text(SplashScreen.errorTitle), findsOneWidget);
      expect(_retry, findsOneWidget);
    });
  });

  testWidgets('warm replay (splash already played in this process): the '
      'short version, wordmark fade, no dot or waveform', (tester) async {
    final app = AppHarness();
    await app.pump(
      tester,
      throughSplash: false,
      overrides: [splashPlayedProvider.overrideWithBuild((_, _) => true)],
    );
    expect(_painterOf(tester).mode, SplashMode.short);
    await _advance(tester, 200);
    final calls = _drawCalls(tester);
    // Only the paper cover that fades the wordmark in.
    expect(_named(calls, #drawCircle), isEmpty);
    expect(_named(calls, #drawLine), isEmpty);
    expect(_named(calls, #drawRect), hasLength(1));
    expect(app.container.read(splashReleasedProvider), isFalse);
    await _advance(tester, 250);
    expect(app.container.read(splashReleasedProvider), isTrue);
    await AppHarness.settle(tester);
    expect(_login, findsOneWidget);
  });

  testWidgets('the full version marks the splash as played', (tester) async {
    final app = await _pumpHolding(tester);
    await tester.pump();
    expect(app.container.read(splashPlayedProvider), isTrue);
    expect(_painterOf(tester).mode, SplashMode.full);
  });

  testWidgets('one semantics node "Voxa", not a header, no live region', (
    tester,
  ) async {
    final handle = tester.ensureSemantics();
    await _pumpHolding(tester);
    await _advance(tester, 720);
    final node = tester.getSemantics(find.byType(SplashStage));
    expect(node.label, 'Voxa');
    expect(node.childrenCount, 0);
    expect(node.flagsCollection.isHeader, isFalse);
    expect(node.flagsCollection.isLiveRegion, isFalse);
    expect(find.bySemanticsLabel('Voxa'), findsOneWidget);
    handle.dispose();
  });

  group('native launch screen (Android 12+)', () {
    Future<(AppHarness, Completer<void>)> pumpBehindLaunchScreen(
      WidgetTester tester, {
      FakeHealthRepo? health,
    }) async {
      final gone = Completer<void>();
      final app = AppHarness(health: health ?? FakeHealthRepo());
      await app.pump(
        tester,
        throughSplash: false,
        launchScreenGone: () => gone.future,
      );
      return (app, gone);
    }

    testWidgets('the still dot waits until the launch screen is gone, then '
        'the whole animation plays', (tester) async {
      final (_, gone) = await pumpBehindLaunchScreen(tester);
      await _advance(tester, 1000);
      // Still frame 0 (hidden under the identical native dot).
      expect(_painterOf(tester).progress.value, 0);
      expect(_named(_drawCalls(tester), #drawCircle), hasLength(1));

      gone.complete();
      await _advance(tester, 720);
      expect(_painterOf(tester).frame.hasBars, isTrue);
      expect(_painterOf(tester).frame.dotAlpha, 0);
    });

    testWidgets('a failure while waiting plays quickly once visible', (
      tester,
    ) async {
      final (app, gone) = await pumpBehindLaunchScreen(tester);
      app.health.calls.single.completeError(_networkError);
      await _advance(tester, 100);
      expect(find.text(SplashScreen.errorTitle), findsNothing);

      gone.complete();
      await _advance(tester, 200);
      expect(_clipperOf(tester).reveal, 1);
      expect(find.text(SplashScreen.errorTitle), findsOneWidget);
    });

    testWidgets('a tap while waiting ends the animation; ready: hand-off', (
      tester,
    ) async {
      final (app, gone) = await pumpBehindLaunchScreen(
        tester,
        health: FakeHealthRepo(autoHealthy: true),
      );
      await tester.tapAt(const Offset(40, 40));
      await tester.pump();
      expect(app.container.read(splashReleasedProvider), isTrue);
      gone.complete();
      await AppHarness.settle(tester);
      expect(_login, findsOneWidget);
    });
  });
}

import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/presentation/splash/launch_screen_gate.dart';
import 'package:voxa/presentation/splash/splash_timeline.dart';

/// Spec 012 AC26: the animation starts when the native launch screen is
/// gone; nothing can keep it on the still dot for good.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() => messenger.setMockMethodCallHandler(launchScreenChannel, null));

  test('iOS and other platforms start at once', () {
    expect(platformLaunchScreenGone(TargetPlatform.iOS), isNull);
    expect(platformLaunchScreenGone(TargetPlatform.macOS), isNull);
  });

  test('Android waits for MainActivity to say "gone"', () async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(launchScreenChannel, (call) async {
      calls.add(call.method);
      return null;
    });
    await platformLaunchScreenGone(TargetPlatform.android);
    expect(calls, ['gone']);
  });

  test('no native handler (or an error) starts at once', () async {
    await platformLaunchScreenGone(TargetPlatform.android);
    messenger.setMockMethodCallHandler(
      launchScreenChannel,
      (call) async => throw PlatformException(code: 'x'),
    );
    await platformLaunchScreenGone(TargetPlatform.android);
  });

  testWidgets('no answer: starts after the timeout at the latest', (
    tester,
  ) async {
    messenger.setMockMethodCallHandler(
      launchScreenChannel,
      (call) => Future<Object?>.delayed(const Duration(days: 1)),
    );
    var done = false;
    unawaited(
      platformLaunchScreenGone(TargetPlatform.android)!
          .then((_) => done = true),
    );
    await tester.pump(
      SplashTimeline.launchScreenTimeout - const Duration(milliseconds: 1),
    );
    expect(done, isFalse);
    await tester.pump(const Duration(milliseconds: 1));
    expect(done, isTrue);
    await tester.pump(const Duration(days: 1));
  });
}

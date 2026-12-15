import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/presentation/splash/splash_timeline.dart';

/// When the native launch screen is gone, so the splash animation is seen
/// from its first frame (spec 012 AC26). `null`: it is already gone (start
/// now). Otherwise a future that completes when it is gone, or after
/// [SplashTimeline.launchScreenTimeout] at the latest.
typedef LaunchScreenGone = Future<void>? Function();

/// On Android 12+ the system splash stays over Flutter's first frames (the
/// same dot underneath) until `MainActivity` removes it and says so on this
/// channel. iOS and older Android show Flutter's first frame directly.
const MethodChannel launchScreenChannel = MethodChannel('voxa/launch_screen');

final launchScreenGoneProvider = Provider<LaunchScreenGone>(
  (ref) =>
      () => platformLaunchScreenGone(defaultTargetPlatform),
);

/// The platform implementation; any failure (no handler, timeout) starts
/// the animation rather than holding the dot.
Future<void>? platformLaunchScreenGone(TargetPlatform platform) {
  if (kIsWeb || platform != TargetPlatform.android) return null;
  return launchScreenChannel
      .invokeMethod<void>('gone')
      .timeout(SplashTimeline.launchScreenTimeout)
      .catchError((Object _) {});
}

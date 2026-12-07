import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';

/// Everything the app wrote to a log while [captureErrors] ran.
class CapturedLogs {
  final List<String> lines = [];

  String get all => lines.join('\n');
}

/// Runs [body] while recording every log sink a device would show:
/// `debugPrint` (dio's logger, the app's error handlers), `print` (zone),
/// `FlutterError.onError` and `PlatformDispatcher.instance.onError`. The
/// previous handlers still run (so test failures still fail), and all of them
/// are restored afterwards, also when [body] throws.
Future<CapturedLogs> captureErrors(Future<void> Function() body) async {
  final logs = CapturedLogs();
  final previousDebugPrint = debugPrint;
  final previousFlutterError = FlutterError.onError;
  final previousPlatformError = PlatformDispatcher.instance.onError;

  debugPrint = (String? message, {int? wrapWidth}) {
    if (message != null) logs.lines.add(message);
  };
  FlutterError.onError = (details) {
    logs.lines.add(details.toString());
    previousFlutterError?.call(details);
  };
  PlatformDispatcher.instance.onError = (error, stack) {
    logs.lines.add('$error');
    return previousPlatformError?.call(error, stack) ?? false;
  };
  try {
    await runZoned(
      body,
      zoneSpecification: ZoneSpecification(
        print: (self, parent, zone, line) => logs.lines.add(line),
      ),
    );
  } finally {
    debugPrint = previousDebugPrint;
    FlutterError.onError = previousFlutterError;
    PlatformDispatcher.instance.onError = previousPlatformError;
  }
  return logs;
}

/// The shared assertion: [log] holds none of [secrets], no bearer header and
/// no JWT.
void expectNoSecrets(String log, Iterable<String> secrets) {
  for (final secret in [...secrets, 'Bearer ', 'eyJ']) {
    expect(log, isNot(contains(secret)), reason: 'leaked: $secret');
  }
}

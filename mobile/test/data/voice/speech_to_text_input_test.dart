import 'dart:async';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:voxa/data/voice/speech_to_text_input.dart';
import 'package:voxa/domain/voice/speech_input.dart';

/// The adapter's mapping of plugin values (the plugin's own types and
/// strings) to the app's enums. The calls into the plugins themselves are
/// a thin shim, verified on a device (build.md).
void main() {
  group('combinePermissions', () {
    final combine = SpeechToTextInput.combinePermissions;

    test('granted only when every permission is', () {
      expect(combine([PermissionStatus.granted]), SpeechPermission.granted);
      expect(
        combine([PermissionStatus.granted, PermissionStatus.granted]),
        SpeechPermission.granted,
      );
      expect(
        combine([PermissionStatus.granted, PermissionStatus.denied]),
        SpeechPermission.denied,
      );
      expect(combine([]), SpeechPermission.denied);
    });

    test('permanently denied or restricted wins', () {
      expect(
        combine([PermissionStatus.granted, PermissionStatus.permanentlyDenied]),
        SpeechPermission.permanentlyDenied,
      );
      expect(
        combine([PermissionStatus.restricted]),
        SpeechPermission.permanentlyDenied,
      );
    });

    test('denied (never asked or asked once) can be asked again', () {
      expect(combine([PermissionStatus.denied]), SpeechPermission.denied);
    });
  });

  test('status strings: notListening = stopped, done = ended', () {
    expect(
      SpeechToTextInput.mapStatus(SpeechToText.notListeningStatus),
      isA<SpeechStopped>(),
    );
    expect(
      SpeechToTextInput.mapStatus(SpeechToText.doneStatus),
      isA<SpeechEnded>(),
    );
    expect(SpeechToTextInput.mapStatus(SpeechToText.listeningStatus), isNull);
  });

  test('error strings map to kinds; unknown ones are "other"', () {
    const expected = {
      'error_no_match': SpeechErrorKind.noSpeech,
      'error_speech_timeout': SpeechErrorKind.noSpeech,
      'error_network': SpeechErrorKind.networkRequired,
      'error_network_timeout': SpeechErrorKind.networkRequired,
      'error_server': SpeechErrorKind.networkRequired,
      'error_server_disconnected': SpeechErrorKind.networkRequired,
      'error_permission': SpeechErrorKind.unavailable,
      'error_speech_recognizer_disabled': SpeechErrorKind.unavailable,
      'error_language_unavailable': SpeechErrorKind.unavailable,
      'error_busy': SpeechErrorKind.other,
      'error_audio_error': SpeechErrorKind.other,
      'error_unknown (42)': SpeechErrorKind.other,
    };
    expected.forEach((message, kind) {
      expect(SpeechToTextInput.mapError(message), kind, reason: message);
    });
  });

  test('on-device language errors switch to the standard recognizer', () {
    expect(
      SpeechToTextInput.isOnDeviceLanguageError('error_language_unavailable'),
      isTrue,
    );
    expect(SpeechToTextInput.isOnDeviceLanguageError('error_network'), isFalse);
  });

  group('initialize', () {
    const permissions = MethodChannel(
      'flutter.baseflow.com/permissions/methods',
    );
    late int requests;

    setUp(() {
      TestWidgetsFlutterBinding.ensureInitialized();
      requests = 0;
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permissions, (call) async {
            requests++;
            final asked = (call.arguments as List).cast<int>();
            // 1 = PermissionStatus.granted
            return {for (final p in asked) p: 1};
          });
    });

    tearDown(() {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(permissions, null);
    });

    test('overlapping calls share one plugin initialize', () async {
      final speech = _GatedSpeech();
      final input = SpeechToTextInput(
        speech: speech,
        platform: TargetPlatform.android,
      );
      final first = input.initialize();
      final second = input.initialize();
      expect(identical(first, second), isTrue);
      await pumpEventQueue();
      speech.gate.complete(true);
      expect(await first, SpeechAvailability.available);
      expect(await second, SpeechAvailability.available);
      expect(speech.initializeCalls, 1);
      expect(requests, 1, reason: 'one OS prompt');

      // Ready: later calls re-check permission but never re-initialize.
      expect(await input.initialize(), SpeechAvailability.available);
      expect(speech.initializeCalls, 1);
    });
  });
}

/// The plugin's initialize, held until [gate] completes.
class _GatedSpeech extends SpeechToText {
  _GatedSpeech() : super.withMethodChannel();

  final gate = Completer<bool>();
  int initializeCalls = 0;

  @override
  Future<bool> initialize({
    SpeechErrorListener? onError,
    SpeechStatusListener? onStatus,
    debugLogging = false,
    Duration finalTimeout = SpeechToText.defaultFinalTimeout,
    List<SpeechConfigOption>? options,
  }) {
    initializeCalls++;
    return gate.future;
  }
}

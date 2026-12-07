import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/app.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/error_reporting.dart';
import 'package:voxa/core/theme/font_licenses.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/domain/voice/speech_output.dart';

/// Development entry point for screenshots of the voice states, where the
/// emulator's microphone and speech service are not usable:
/// `flutter run -t lib/dev/main_voice_demo.dart --dart-define=...`
///
/// - `VOICE_DEMO_PERMISSION`: `granted` (default), `ask` (rationale, then
///   granted), `denied`, `blocked` (permanently denied) or `unavailable`.
/// - `VOICE_DEMO_ERROR`: `noSpeech`, `networkRequired` or `other` to end
///   each session with that error before any words.
/// - `VOICE_DEMO_FIRST_WORD_MS` (default 2500): the "Listening…" placeholder
///   shows this long before the scripted words appear.
///
/// Everything else is the real app against the configured backend. Replies
/// are "read aloud" by a silent stand-in that stays in the speaking state
/// for 30 seconds (or until stopped). The release app (`lib/main.dart`)
/// never imports this file.
void main() {
  if (kReleaseMode) {
    throw StateError('The voice demo is a development tool only.');
  }
  registerFontLicenses();
  ErrorReporting.install();
  runApp(
    ProviderScope(
      overrides: [
        speechInputProvider.overrideWithValue(_ScriptedSpeechInput()),
        speechOutputProvider.overrideWithValue(_SilentSpeechOutput()),
      ],
      child: const VoxaApp(),
    ),
  );
}

const String _permissionMode = String.fromEnvironment(
  'VOICE_DEMO_PERMISSION',
  defaultValue: 'granted',
);
const String _errorMode = String.fromEnvironment('VOICE_DEMO_ERROR');
const int _firstWordMs = int.fromEnvironment(
  'VOICE_DEMO_FIRST_WORD_MS',
  defaultValue: 2500,
);

const List<String> _script = [
  'Plan',
  'a',
  'relaxing',
  'weekend',
  'in',
  'Lisbon',
  'with',
  'good',
  'food',
  'and',
  'a',
  'walk',
  'by',
  'the',
  'river',
];

class _ScriptedSpeechInput implements SpeechInput {
  bool _asked = false;
  StreamController<SpeechEvent>? _session;
  Timer? _timer;
  String _heard = '';

  @override
  Future<SpeechPermission> permission() async => switch (_permissionMode) {
    'granted' || 'unavailable' => SpeechPermission.granted,
    'blocked' => SpeechPermission.permanentlyDenied,
    _ => _asked ? SpeechPermission.granted : SpeechPermission.denied,
  };

  @override
  Future<SpeechAvailability> initialize() async {
    // Long enough to capture the "starting" state.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    switch (_permissionMode) {
      case 'denied':
        return SpeechAvailability.permissionDenied;
      case 'blocked':
        return SpeechAvailability.permissionPermanentlyDenied;
      case 'unavailable':
        return SpeechAvailability.unavailable;
      default:
        _asked = true;
        return SpeechAvailability.available;
    }
  }

  @override
  Stream<SpeechEvent> listen({String? localeId}) {
    _close();
    final session = StreamController<SpeechEvent>();
    _session = session;
    _heard = '';
    var index = 0;
    _timer = Timer(const Duration(milliseconds: _firstWordMs), () {
      if (_errorMode.isNotEmpty) {
        // Fails before any words, so the error message shows (words heard
        // before a no-speech timeout would be sent instead).
        session.add(
          SpeechError(switch (_errorMode) {
            'noSpeech' => SpeechErrorKind.noSpeech,
            'networkRequired' => SpeechErrorKind.networkRequired,
            _ => SpeechErrorKind.other,
          }),
        );
        return;
      }
      _timer = Timer.periodic(const Duration(milliseconds: 350), (timer) {
        if (index >= _script.length) {
          timer.cancel();
          return;
        }
        _heard = _script.take(++index).join(' ');
        session.add(SpeechPartial(_heard));
      });
    });
    return session.stream;
  }

  @override
  Future<void> stop() async {
    _timer?.cancel();
    final session = _session;
    if (session == null) return;
    session.add(const SpeechStopped());
    // Long enough to capture the "finishing" state.
    await Future<void>.delayed(const Duration(milliseconds: 1200));
    if (!session.isClosed) {
      session
        ..add(SpeechFinal(_heard))
        ..add(const SpeechEnded());
    }
    _close();
  }

  @override
  Future<void> cancel() async => _close();

  void _close() {
    _timer?.cancel();
    final session = _session;
    _session = null;
    if (session != null && !session.isClosed) unawaited(session.close());
  }
}

class _SilentSpeechOutput implements SpeechOutput {
  Completer<void>? _current;

  @override
  Future<bool> get isAvailable async => true;

  @override
  Future<void> speak(String text) {
    final current = Completer<void>();
    _current = current;
    Timer(const Duration(seconds: 30), () {
      if (!current.isCompleted) current.complete();
    });
    return current.future;
  }

  @override
  Future<void> stop() async {
    final current = _current;
    if (current != null && !current.isCompleted) current.complete();
  }
}

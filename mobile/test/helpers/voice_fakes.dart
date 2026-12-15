import 'dart:async';

import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/domain/voice/app_settings_opener.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/domain/voice/speech_output.dart';
import 'package:voxa/domain/voice/tts_preference_store.dart';

/// A scripted recognizer: tests drive each session with [partial],
/// [finalResult], [error], [stopped] and [end]. No platform channels.
class FakeSpeechInput implements SpeechInput {
  /// What [permission] reports (no prompt).
  SpeechPermission permissionStatus = SpeechPermission.granted;

  /// What [initialize] returns (after the "OS prompt").
  SpeechAvailability availability = SpeechAvailability.available;

  /// When set, [initialize] waits for it (the OS prompt is up).
  Completer<SpeechAvailability>? initializeGate;

  /// [stop] delivers the last partial as the final result, like the plugin.
  bool finalOnStop = true;

  int permissionCalls = 0;
  int initializeCalls = 0;
  int listenCalls = 0;
  int stopCalls = 0;
  int cancelCalls = 0;
  StreamController<SpeechEvent>? _session;
  String _last = '';

  bool get listening => _session != null && !_session!.isClosed;

  @override
  Future<SpeechPermission> permission() async {
    permissionCalls++;
    return permissionStatus;
  }

  @override
  Future<SpeechAvailability> initialize() async {
    initializeCalls++;
    final gate = initializeGate;
    if (gate != null) return gate.future;
    return availability;
  }

  @override
  Stream<SpeechEvent> listen({String? localeId}) {
    listenCalls++;
    _last = '';
    final session = StreamController<SpeechEvent>();
    _session = session;
    return session.stream;
  }

  void _add(SpeechEvent event) {
    final session = _session;
    if (session != null && !session.isClosed) session.add(event);
  }

  void partial(String text) {
    _last = text;
    _add(SpeechPartial(text));
  }

  void finalResult(String text) => _add(SpeechFinal(text));

  void error(SpeechErrorKind kind) => _add(SpeechError(kind));

  void stopped() => _add(const SpeechStopped());

  void end() {
    _add(const SpeechEnded());
    unawaited(_session?.close());
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    if (!finalOnStop) return;
    stopped();
    finalResult(_last);
    end();
  }

  @override
  Future<void> cancel() async {
    cancelCalls++;
    await _session?.close();
  }
}

/// Records what would be spoken; each utterance lasts until [finishSpeaking]
/// or [stop].
class FakeSpeechOutput implements SpeechOutput {
  final List<String> spoken = [];
  int stopCalls = 0;
  Completer<void>? _current;

  /// When set, [stop] waits for it (the engine is slow to stop).
  Completer<void>? stopGate;

  bool get speaking => _current != null && !_current!.isCompleted;

  /// What [isAvailable] reports (a device without a speech engine: false).
  bool available = true;

  @override
  Future<bool> get isAvailable async => available;

  @override
  Future<void> speak(String text) {
    spoken.add(text);
    final current = Completer<void>();
    _current = current;
    return current.future;
  }

  void finishSpeaking() {
    final current = _current;
    if (current != null && !current.isCompleted) current.complete();
  }

  @override
  Future<void> stop() async {
    stopCalls++;
    finishSpeaking();
    final gate = stopGate;
    if (gate != null) await gate.future;
  }
}

class FakeSettingsOpener implements AppSettingsOpener {
  int opens = 0;

  @override
  Future<bool> open() async {
    opens++;
    return true;
  }
}

class InMemoryTtsPreferenceStore implements TtsPreferenceStore {
  InMemoryTtsPreferenceStore([this.value]);

  bool? value;
  int writes = 0;

  @override
  Future<bool> read() async => value ?? TtsPreferenceStore.defaultEnabled;

  @override
  Future<void> write(bool enabled) async {
    writes++;
    value = enabled;
  }

  int clears = 0;

  @override
  Future<void> clear() async {
    clears++;
    value = null;
  }
}

/// The voice edges, faked, for one test.
class VoiceFakes {
  VoiceFakes({FakeSpeechInput? input, FakeSpeechOutput? output})
    : input = input ?? FakeSpeechInput(),
      output = output ?? FakeSpeechOutput();

  final FakeSpeechInput input;
  final FakeSpeechOutput output;
  final FakeSettingsOpener settings = FakeSettingsOpener();
  final InMemoryTtsPreferenceStore preference = InMemoryTtsPreferenceStore();

  List<Override> get overrides => [
    speechInputProvider.overrideWithValue(input),
    speechOutputProvider.overrideWithValue(output),
    appSettingsOpenerProvider.overrideWithValue(settings),
    ttsPreferenceStoreProvider.overrideWithValue(preference),
  ];
}

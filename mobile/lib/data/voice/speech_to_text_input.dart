import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:speech_to_text/speech_recognition_error.dart';
import 'package:speech_to_text/speech_recognition_result.dart';
import 'package:speech_to_text/speech_to_text.dart';
import 'package:voxa/domain/voice/speech_input.dart';

/// [SpeechInput] on the platform recognizer (speech_to_text) with the
/// permission flow from permission_handler, so the app shows its own
/// rationale before the OS prompt and can tell "permanently denied" apart
/// (speech_to_text cannot).
///
/// - One plugin instance, initialized once: its status and error callbacks
///   cannot be replaced later, so they route to the current session.
/// - `androidNoBluetooth`: no Bluetooth ("Nearby devices") prompt.
/// - On-device recognition is requested on Android (the plugin falls back to
///   the standard recognizer when there is none). Not on iOS: the plugin
///   cannot report support up front and its unsupported path fails the
///   listen call. See README "Pending before release".
/// - `debugLogging` stays off and recognized words are never logged.
class SpeechToTextInput implements SpeechInput {
  SpeechToTextInput({SpeechToText? speech, TargetPlatform? platform})
    : _speech = speech ?? SpeechToText(),
      _platform = platform ?? defaultTargetPlatform;

  final SpeechToText _speech;
  final TargetPlatform _platform;
  bool _ready = false;
  Future<SpeechAvailability>? _initializing;
  bool _preferOnDevice = true;
  bool _sessionOnDevice = false;
  StreamController<SpeechEvent>? _session;

  bool get _isIos => _platform == TargetPlatform.iOS;

  List<Permission> get _permissions => [
    Permission.microphone,
    if (_isIos) Permission.speech,
  ];

  @override
  Future<SpeechPermission> permission() async {
    try {
      final statuses = [for (final p in _permissions) await p.status];
      return combinePermissions(statuses);
    } on Exception {
      return SpeechPermission.denied;
    }
  }

  /// Overlapping calls share one in-flight call, so the plugin and the OS
  /// prompt are never started twice.
  @override
  Future<SpeechAvailability> initialize() =>
      _initializing ??= _initialize().whenComplete(() => _initializing = null);

  Future<SpeechAvailability> _initialize() async {
    final SpeechPermission permission;
    try {
      final statuses = await _permissions.request();
      permission = combinePermissions(statuses.values);
    } on Exception {
      return SpeechAvailability.unavailable;
    }
    switch (permission) {
      case SpeechPermission.denied:
        return SpeechAvailability.permissionDenied;
      case SpeechPermission.permanentlyDenied:
        return SpeechAvailability.permissionPermanentlyDenied;
      case SpeechPermission.granted:
        break;
    }
    if (!_ready) {
      try {
        _ready = await _speech.initialize(
          onStatus: _onStatus,
          onError: _onError,
          options: [SpeechToText.androidNoBluetooth],
        );
      } on Exception {
        _ready = false;
      }
    }
    return _ready
        ? SpeechAvailability.available
        : SpeechAvailability.unavailable;
  }

  @override
  Stream<SpeechEvent> listen({String? localeId}) {
    _closeSession();
    final session = StreamController<SpeechEvent>();
    _session = session;
    _sessionOnDevice = _preferOnDevice && !_isIos;
    unawaited(_start(session, localeId));
    return session.stream;
  }

  Future<void> _start(
    StreamController<SpeechEvent> session,
    String? localeId,
  ) async {
    try {
      await _speech.listen(
        onResult: (result) => _onResult(session, result),
        listenOptions: SpeechListenOptions(
          partialResults: true,
          onDevice: _sessionOnDevice,
          listenMode: ListenMode.dictation,
          cancelOnError: true,
          autoPunctuation: true,
          localeId: localeId,
          // iOS recognizes at most one minute of audio per request.
          listenFor: const Duration(minutes: 1),
          pauseFor: const Duration(seconds: 4),
        ),
      );
    } on Exception {
      _emit(session, const SpeechError(SpeechErrorKind.other));
      _end(session);
    }
  }

  void _onResult(
    StreamController<SpeechEvent> session,
    SpeechRecognitionResult result,
  ) {
    _emit(
      session,
      result.finalResult
          ? SpeechFinal(result.recognizedWords)
          : SpeechPartial(result.recognizedWords),
    );
  }

  void _onStatus(String status) {
    final session = _session;
    if (session == null) return;
    switch (mapStatus(status)) {
      case SpeechStopped():
        _emit(session, const SpeechStopped());
      case SpeechEnded():
        _end(session);
      default:
        break;
    }
  }

  void _onError(SpeechRecognitionError error) {
    final session = _session;
    if (session == null) return;
    var kind = mapError(error.errorMsg);
    if (_sessionOnDevice && isOnDeviceLanguageError(error.errorMsg)) {
      // The on-device recognizer lacks this language: use the standard
      // recognizer from the next session on.
      _preferOnDevice = false;
      kind = SpeechErrorKind.other;
    }
    _emit(session, SpeechError(kind));
  }

  void _emit(StreamController<SpeechEvent> session, SpeechEvent event) {
    if (identical(session, _session) && !session.isClosed) session.add(event);
  }

  void _end(StreamController<SpeechEvent> session) {
    _emit(session, const SpeechEnded());
    if (identical(session, _session)) _closeSession();
  }

  void _closeSession() {
    final session = _session;
    _session = null;
    if (session != null && !session.isClosed) unawaited(session.close());
  }

  @override
  Future<void> stop() async {
    try {
      await _speech.stop();
    } on Exception {
      final session = _session;
      if (session != null) _end(session);
    }
  }

  @override
  Future<void> cancel() async {
    _closeSession();
    try {
      await _speech.cancel();
    } on Exception {
      // Nothing to clean up: the session is already closed.
    }
  }

  /// Granted only when every needed permission is; permanently denied (or
  /// restricted by the device owner) when any is.
  @visibleForTesting
  static SpeechPermission combinePermissions(
    Iterable<PermissionStatus> statuses,
  ) {
    if (statuses.any((s) => s.isPermanentlyDenied || s.isRestricted)) {
      return SpeechPermission.permanentlyDenied;
    }
    if (statuses.isNotEmpty &&
        statuses.every((s) => s.isGranted || s.isLimited)) {
      return SpeechPermission.granted;
    }
    return SpeechPermission.denied;
  }

  /// speech_to_text status strings: `notListening` (microphone closed, a
  /// final result may follow) and `done` (final result delivered).
  @visibleForTesting
  static SpeechEvent? mapStatus(String status) => switch (status) {
    SpeechToText.notListeningStatus => const SpeechStopped(),
    SpeechToText.doneStatus => const SpeechEnded(),
    _ => null,
  };

  /// speech_to_text error strings (Android and iOS) to [SpeechErrorKind].
  @visibleForTesting
  static SpeechErrorKind mapError(String errorMsg) => switch (errorMsg) {
    'error_no_match' || 'error_speech_timeout' => SpeechErrorKind.noSpeech,
    'error_network' ||
    'error_network_timeout' ||
    'error_server' ||
    'error_server_disconnected' => SpeechErrorKind.networkRequired,
    'error_permission' ||
    'error_insufficient_permissions' ||
    'error_speech_recognizer_disabled' ||
    'error_speech_recognizer_request_not_authorized' ||
    'error_language_not_supported' ||
    'error_language_unavailable' ||
    'error_assets_not_installed' => SpeechErrorKind.unavailable,
    _ => SpeechErrorKind.other,
  };

  @visibleForTesting
  static bool isOnDeviceLanguageError(String errorMsg) => const {
    'error_language_not_supported',
    'error_language_unavailable',
    'error_assets_not_installed',
  }.contains(errorMsg);
}

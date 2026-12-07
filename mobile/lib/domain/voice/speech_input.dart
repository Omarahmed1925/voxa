/// Speech-to-text behind an interface: the platform plugin lives only in the
/// data layer, view models and tests use this contract (fakes in tests).
///
/// Privacy: transcript text is user data. It exists only in [SpeechPartial]
/// and [SpeechFinal], is never logged, and no `toString` here contains it.
library;

/// Whether voice input can start, after asking for permission if needed.
enum SpeechAvailability {
  available,
  permissionDenied,
  permissionPermanentlyDenied,

  /// No speech recognizer on this device (or it failed to start).
  unavailable,
}

/// The microphone (and, on iOS, speech recognition) permission, read
/// without prompting.
enum SpeechPermission {
  granted,

  /// Not granted yet, or denied once: asking again may show the prompt.
  denied,

  /// The OS will not prompt again: only Settings can change it.
  permanentlyDenied,
}

/// Why a listening session failed. The recognizer's own messages are dropped.
enum SpeechErrorKind {
  /// Nothing was recognized (silence, no match, timeout).
  noSpeech,

  /// The recognizer needs a connection and could not reach its service.
  networkRequired,

  /// The recognizer is missing, disabled or not allowed to run.
  unavailable,
  other,
}

/// One event of a listening session, in order: partials, then a final
/// result or an error, then [SpeechEnded].
sealed class SpeechEvent {
  const SpeechEvent();
}

/// Words recognized so far (replaces the previous partial).
final class SpeechPartial extends SpeechEvent {
  const SpeechPartial(this.text);

  final String text;

  @override
  String toString() => 'SpeechPartial';
}

/// The final transcript of the utterance.
final class SpeechFinal extends SpeechEvent {
  const SpeechFinal(this.text);

  final String text;

  @override
  String toString() => 'SpeechFinal';
}

/// The microphone closed (pause, timeout or [SpeechInput.stop]); a final
/// result may still follow.
final class SpeechStopped extends SpeechEvent {
  const SpeechStopped();

  @override
  String toString() => 'SpeechStopped';
}

final class SpeechError extends SpeechEvent {
  const SpeechError(this.kind);

  final SpeechErrorKind kind;

  @override
  String toString() => 'SpeechError($kind)';
}

/// The session is over; the stream closes after this.
final class SpeechEnded extends SpeechEvent {
  const SpeechEnded();

  @override
  String toString() => 'SpeechEnded';
}

abstract interface class SpeechInput {
  /// The current permission, without prompting.
  Future<SpeechPermission> permission();

  /// Asks for the permission if needed (the OS prompt) and prepares the
  /// recognizer. Safe to call before every session: the recognizer is set up
  /// once, the permission is checked each time (Android one-time grants).
  Future<SpeechAvailability> initialize();

  /// Starts one listening session. Call only after [initialize] returned
  /// [SpeechAvailability.available].
  Stream<SpeechEvent> listen({String? localeId});

  /// Stops listening and delivers the final result.
  Future<void> stop();

  /// Stops listening and discards the session (no final result).
  Future<void> cancel();
}

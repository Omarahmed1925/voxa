import 'dart:async';

import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/validation/message_rules.dart';
import 'package:voxa/domain/voice/speakable_text.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/domain/voice/speech_output.dart';
import 'package:voxa/presentation/providers/chat_view_model.dart';
import 'package:voxa/presentation/providers/talk_view_model.dart';
import 'package:voxa/presentation/providers/tts_preference_view_model.dart';

/// Where the voice flow is. Only one of [listening] and [speaking] is ever
/// active, so Voxa never speaks into its own microphone.
enum VoicePhase {
  idle,

  /// The pre-prompt rationale is up; waiting for "Continue" or "Not now".
  rationale,

  /// Checking or asking for the permission (the OS prompt may be up).
  requestingPermission,
  listening,

  /// The microphone closed; waiting for the final transcript.
  finalizing,

  /// The transcript is being sent through the chat (the normal send path).
  sending,

  /// A reply is being read aloud.
  speaking,
}

/// A one-off message for the user (shown as a toast by the screen).
enum VoiceNotice {
  noSpeech,
  networkRequired,
  unavailable,
  failed,
  permissionDenied,
  permanentlyDenied,

  /// The transcript is over the message limit: it went to the text field.
  tooLong,
}

/// The voice flow's state. [transcript] is memory only, never logged
/// ([toString] leaves it out), and cleared when listening ends.
class VoiceState {
  const VoiceState({
    this.phase = VoicePhase.idle,
    this.transcript = '',
    this.unavailable = false,
    this.notice,
    this.noticeSeq = 0,
    this.draft,
    this.draftSeq = 0,
  });

  final VoicePhase phase;

  /// Live words while listening and finalizing; the sent text while sending.
  final String transcript;

  /// No recognizer on this device: the mic shows why instead of listening.
  final bool unavailable;

  /// The latest notice; a new one bumps [noticeSeq].
  final VoiceNotice? notice;
  final int noticeSeq;

  /// Text for the composer (a transcript that could not be sent as is); a
  /// new one bumps [draftSeq].
  final String? draft;
  final int draftSeq;

  /// The microphone is open or its final result is pending.
  bool get capturing =>
      phase == VoicePhase.listening || phase == VoicePhase.finalizing;

  VoiceState _copy({
    VoicePhase? phase,
    String? transcript,
    bool? unavailable,
    VoiceNotice? notice,
    String? draft,
  }) => VoiceState(
    phase: phase ?? this.phase,
    transcript: transcript ?? this.transcript,
    unavailable: unavailable ?? this.unavailable,
    notice: notice ?? this.notice,
    noticeSeq: notice == null ? noticeSeq : noticeSeq + 1,
    draft: draft ?? this.draft,
    draftSeq: draft == null ? draftSeq : draftSeq + 1,
  );

  @override
  String toString() =>
      'VoiceState(phase: ${phase.name}, unavailable: $unavailable, '
      'notice: ${notice?.name})';
}

/// The Assistant screen's voice input and spoken replies, for one
/// conversation. The final transcript goes through [ChatViewModel.send], the
/// same path as typed text. A reply is read aloud only when it answers a send
/// made while this screen is open (typed or spoken), never history.
class VoiceViewModel extends Notifier<VoiceState> {
  VoiceViewModel(this.conversationId);

  final String conversationId;

  /// How long to wait for the final result after the microphone closes
  /// before using the last partial result.
  static const Duration finalizeTimeout = Duration(seconds: 3);

  /// A listening session never runs longer than this (the recognizers stop
  /// at about a minute on their own).
  static const Duration maxListening = Duration(seconds: 75);

  late SpeechInput _input;
  late SpeechOutput _output;
  StreamSubscription<SpeechEvent>? _session;
  Timer? _timer;
  bool _sessionDone = true;
  bool _permanentlyDenied = false;
  bool _inBackground = false;
  int _utterance = 0;

  /// The reply in flight was asked in Talk: Talk reads it, never this.
  bool _talkTurn = false;

  @override
  VoiceState build() {
    _input = ref.read(speechInputProvider);
    _output = ref.read(speechOutputProvider);
    ref.listen(chatViewModelProvider(conversationId), _onChat);
    ref.listen(ttsPreferenceProvider, (previous, next) {
      if (next.value == false) unawaited(stopSpeaking());
    });
    ref.onDispose(_onDispose);
    return const VoiceState();
  }

  /// Talk is open over this chat (spec 011 D5): it owns the mic and the
  /// speech, so this view model neither listens nor reads aloud.
  bool get _talkOpen => ref.read(talkViewModelProvider(conversationId).exists);

  bool get _awaitingReply =>
      ref.read(chatViewModelProvider(conversationId)).value?.awaitingReply ??
      false;

  /// The mic button. Idle: start (rationale first if needed). Listening:
  /// stop and send. Speaking: stop reading and start listening. Ignored
  /// while busy or while a reply is pending.
  Future<void> onMicTap() async {
    if (_talkOpen) return;
    switch (state.phase) {
      case VoicePhase.listening:
        return _stopListening();
      case VoicePhase.rationale ||
          VoicePhase.requestingPermission ||
          VoicePhase.finalizing ||
          VoicePhase.sending:
        return;
      case VoicePhase.speaking:
        // Claim the mic before the first await: a second tap now sees
        // requestingPermission and is ignored, so _begin runs once.
        _utterance++;
        state = state._copy(
          phase: VoicePhase.requestingPermission,
          transcript: '',
        );
        await _output.stop();
        if (!ref.mounted || state.phase != VoicePhase.requestingPermission) {
          return;
        }
      case VoicePhase.idle:
        break;
    }
    if (_awaitingReply) {
      if (state.phase != VoicePhase.idle) _idle();
      return;
    }
    await _begin();
  }

  Future<void> _begin() async {
    if (state.unavailable) {
      _idle(notice: VoiceNotice.unavailable);
      return;
    }
    if (_permanentlyDenied) {
      _idle(notice: VoiceNotice.permanentlyDenied);
      return;
    }
    state = state._copy(phase: VoicePhase.requestingPermission);
    final permission = await _input.permission();
    if (!ref.mounted || state.phase != VoicePhase.requestingPermission) return;
    switch (permission) {
      case SpeechPermission.granted:
        await _initializeAndListen();
      case SpeechPermission.denied:
        state = state._copy(phase: VoicePhase.rationale);
      case SpeechPermission.permanentlyDenied:
        _permanentlyDenied = true;
        _idle(notice: VoiceNotice.permanentlyDenied);
    }
  }

  /// The rationale's answer: "Continue" asks the OS, "Not now" does nothing.
  Future<void> onRationaleResult({required bool accepted}) async {
    if (state.phase != VoicePhase.rationale) return;
    if (!accepted) {
      _idle();
      return;
    }
    await _initializeAndListen();
  }

  Future<void> _initializeAndListen() async {
    state = state._copy(phase: VoicePhase.requestingPermission);
    final availability = await _input.initialize();
    if (!ref.mounted || state.phase != VoicePhase.requestingPermission) return;
    switch (availability) {
      case SpeechAvailability.available:
        if (_inBackground) {
          _idle();
        } else {
          await _listen();
        }
      case SpeechAvailability.permissionDenied:
        _idle(notice: VoiceNotice.permissionDenied);
      case SpeechAvailability.permissionPermanentlyDenied:
        _permanentlyDenied = true;
        _idle(notice: VoiceNotice.permanentlyDenied);
      case SpeechAvailability.unavailable:
        state = state._copy(unavailable: true);
        _idle(notice: VoiceNotice.unavailable);
    }
  }

  Future<void> _listen() async {
    // Never listen while speaking.
    _utterance++;
    await _output.stop();
    if (!ref.mounted || state.phase != VoicePhase.requestingPermission) return;
    _sessionDone = false;
    state = state._copy(phase: VoicePhase.listening, transcript: '');
    _session = _input.listen().listen(
      _onEvent,
      onDone: () => unawaited(_finish(state.transcript)),
      onError: (Object _) => _fail(SpeechErrorKind.other),
    );
    _timer = Timer(maxListening, () => unawaited(_stopListening()));
  }

  void _onEvent(SpeechEvent event) {
    if (_sessionDone || !ref.mounted) return;
    switch (event) {
      case SpeechPartial(:final text):
        state = state._copy(transcript: text);
      case SpeechFinal(:final text):
        unawaited(_finish(text));
      case SpeechStopped():
        if (state.phase == VoicePhase.listening) {
          state = state._copy(phase: VoicePhase.finalizing);
          _armFinalizeTimer();
        }
      case SpeechError(:final kind):
        if (kind == SpeechErrorKind.noSpeech &&
            state.transcript.trim().isNotEmpty) {
          // Words were heard before the timeout: keep them.
          unawaited(_finish(state.transcript));
        } else {
          _fail(kind);
        }
      case SpeechEnded():
        unawaited(_finish(state.transcript));
    }
  }

  Future<void> _stopListening() async {
    if (_sessionDone || state.phase != VoicePhase.listening) return;
    state = state._copy(phase: VoicePhase.finalizing);
    _armFinalizeTimer();
    await _input.stop();
  }

  void _armFinalizeTimer() {
    _timer?.cancel();
    _timer = Timer(finalizeTimeout, () => unawaited(_finish(state.transcript)));
  }

  Future<void> _finish(String text) async {
    if (_sessionDone || !ref.mounted) return;
    _releaseRecognizer();
    final content = text.trim();
    if (content.isEmpty) {
      _idle(notice: VoiceNotice.noSpeech);
      return;
    }
    if (!MessageRules.canSend(content)) {
      // Never cut silently: the user edits it in the text field.
      _idle(notice: VoiceNotice.tooLong, draft: content);
      return;
    }
    state = state._copy(phase: VoicePhase.sending, transcript: content);
    final sent = await ref
        .read(chatViewModelProvider(conversationId).notifier)
        .send(content);
    if (!ref.mounted) return;
    if (!sent) {
      _idle(draft: content);
    } else if (state.phase == VoicePhase.sending) {
      _idle();
    }
  }

  void _fail(SpeechErrorKind kind) {
    if (_sessionDone || !ref.mounted) return;
    _releaseRecognizer();
    _idle(
      notice: switch (kind) {
        SpeechErrorKind.noSpeech => VoiceNotice.noSpeech,
        SpeechErrorKind.networkRequired => VoiceNotice.networkRequired,
        SpeechErrorKind.unavailable => VoiceNotice.unavailable,
        SpeechErrorKind.other => VoiceNotice.failed,
      },
    );
  }

  /// Every end of a session (final, ended, pause, timeout, error) cancels
  /// the recognizer, so the mic is never left open. A no-op in the plugin
  /// when it has already stopped by itself.
  void _releaseRecognizer() {
    _closeSession();
    unawaited(_input.cancel());
  }

  void _closeSession() {
    _sessionDone = true;
    _timer?.cancel();
    _timer = null;
    final session = _session;
    _session = null;
    if (session != null) unawaited(session.cancel());
  }

  void _idle({VoiceNotice? notice, String? draft}) {
    state = state._copy(
      phase: VoicePhase.idle,
      transcript: '',
      notice: notice,
      draft: draft,
    );
  }

  // ---- spoken replies ----

  void _onChat(AsyncValue<ChatState>? previous, AsyncValue<ChatState> next) {
    final before = previous?.value;
    final after = next.value;
    if (after != null &&
        after.awaitingReply &&
        !(before?.awaitingReply ?? false)) {
      _talkTurn = _talkOpen;
    }
    // A new send stops the previous reply being read aloud.
    if (after != null &&
        after.awaitingReply &&
        !(before?.awaitingReply ?? false) &&
        state.phase == VoicePhase.speaking) {
      unawaited(stopSpeaking());
    }
    // Streamed replies: only the stored reply after `done` is spoken, never
    // the deltas (they are not in [ChatState.messages]); nothing on failure.
    // Only a reply to a send in flight while this screen was open: never the
    // history loaded on open or older pages.
    if (before == null || after == null || !before.awaitingReply) return;
    final reply = after.messages.isEmpty ? null : after.messages.last;
    // An image reply is never read aloud (its content is the prompt).
    if (reply == null || reply.isUser || reply.isImage) return;
    if (before.messages.any((m) => m.id == reply.id)) return;
    unawaited(_speakReply(reply.content));
  }

  Future<void> _speakReply(String content) async {
    if (!ref.read(ttsPreferenceProvider.notifier).enabled ||
        _inBackground ||
        _talkOpen ||
        _talkTurn) {
      return;
    }
    if (state.capturing ||
        state.phase == VoicePhase.rationale ||
        state.phase == VoicePhase.requestingPermission) {
      return;
    }
    final text = speakableText(content);
    if (text.isEmpty) return;
    final utterance = ++_utterance;
    state = state._copy(phase: VoicePhase.speaking, transcript: '');
    await _output.speak(text);
    if (ref.mounted &&
        utterance == _utterance &&
        state.phase == VoicePhase.speaking) {
      _idle();
    }
  }

  /// Stops reading aloud now (the reply stays on screen).
  Future<void> stopSpeaking() async {
    _utterance++;
    if (state.phase == VoicePhase.speaking) _idle();
    await _output.stop();
  }

  /// Talk opens over this chat: stop reading aloud and listening now. The
  /// stored read-aloud preference is not touched.
  void yieldToTalk() {
    _utterance++;
    if (state.capturing) _releaseRecognizer();
    if (state.phase != VoicePhase.idle && state.phase != VoicePhase.sending) {
      _idle();
    }
    unawaited(_output.stop());
  }

  // ---- platform ----

  /// Leaving the foreground stops speech and cancels listening: no audio is
  /// captured or played while Voxa is not in front.
  void onLifecycleChanged(AppLifecycleState lifecycle) {
    switch (lifecycle) {
      case AppLifecycleState.resumed:
        _inBackground = false;
        // The user may have changed the permission in Settings.
        _permanentlyDenied = false;
      case AppLifecycleState.inactive:
        _suspend();
      case AppLifecycleState.hidden ||
          AppLifecycleState.paused ||
          AppLifecycleState.detached:
        _inBackground = true;
        _suspend();
    }
  }

  void _suspend() {
    if (state.capturing) {
      _releaseRecognizer();
      _idle();
    }
    if (state.phase == VoicePhase.speaking) unawaited(stopSpeaking());
  }

  /// "Open settings" on the permanently-denied notice.
  Future<void> openSettings() => ref.read(appSettingsOpenerProvider).open();

  void _onDispose() {
    final capturing = !_sessionDone;
    _closeSession();
    if (capturing) unawaited(_input.cancel());
    _utterance++;
    unawaited(_output.stop());
  }
}

/// One per open conversation; disposed with the screen, which stops speech
/// and cancels listening.
final voiceViewModelProvider = NotifierProvider.autoDispose
    .family<VoiceViewModel, VoiceState, String>(VoiceViewModel.new);

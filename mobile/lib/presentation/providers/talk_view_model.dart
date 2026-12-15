import 'dart:async';
import 'dart:collection';
import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart' show AppLifecycleState;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/validation/message_rules.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/domain/voice/sentence_segmenter.dart';
import 'package:voxa/domain/voice/speakable_text.dart';
import 'package:voxa/domain/voice/speech_input.dart';
import 'package:voxa/domain/voice/speech_output.dart';
import 'package:voxa/presentation/providers/chat_view_model.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';

/// Where the Talk loop is (spec 011 D1). Each phase has an icon and a line
/// of text on screen and is announced when it starts.
enum TalkPhase {
  /// Permission, recognizer, speech engine and quota are being checked.
  checking,

  /// The microphone rationale is up (permission not granted yet).
  rationale,

  /// The microphone is open; partial words arrive.
  listening,

  /// Sent; no reply text yet.
  thinking,

  /// The reply is arriving and/or being read aloud.
  speaking,

  /// The next question waits for an interrupted reply to finish (the server
  /// stores it; one reply at a time).
  finishing,

  /// A send or the recognizer failed: Retry or Back to chat.
  error,

  /// The daily chat limit is used up: Back to chat only.
  limit,

  /// No recognizer or no speech engine on this device.
  unavailable,

  /// The microphone permission was refused (or is off in Settings).
  permission;

  /// The loop is running: mic, send or speech may be active.
  bool get inLoop =>
      this == listening ||
      this == thinking ||
      this == speaking ||
      this == finishing;

  /// A tap on the Talk view stops the reply and listens again.
  bool get interruptible => this == thinking || this == speaking;
}

/// Why Talk cannot run on this device.
enum TalkUnavailable { recognizer, speechEngine }

/// A problem found on the phone (not sent by the server).
enum TalkProblem {
  /// The recognizer needs a connection.
  networkRequired,

  /// The recognizer stopped with an error.
  recognizerFailed,

  /// The words were over the message limit.
  tooLong,

  /// The conversation could not be loaded.
  notLoaded,
}

/// Why the Talk view closed itself (the screen pops and may show a toast).
enum TalkExit {
  /// Stop, or Back to chat.
  stopped,

  /// Two empty results in a row.
  silence,

  /// The session reached [TalkViewModel.maxTurns].
  turnCap,

  /// The app left the foreground.
  background,

  /// The request was for an image: the chat shows it.
  image,

  /// "Type instead" on the unavailable view (the composer gets focus).
  typeInstead,

  /// "Not now" on the microphone rationale.
  notNow,

  /// The conversation was deleted.
  gone,
}

/// The Talk view's state. [transcript] (what the user said) is memory only
/// and never in [toString]; the reply text is [TalkViewModel.reply].
@immutable
class TalkState {
  const TalkState({
    this.phase = TalkPhase.checking,
    this.transcript = '',
    this.turnsLeft,
    this.failure,
    this.problem,
    this.retryAfterSeconds,
    this.limitResetsAt,
    this.permanentlyDenied = false,
    this.unavailable,
    this.exit,
  });

  final TalkPhase phase;

  /// Live words while listening; the sent words while thinking/speaking.
  final String transcript;

  /// Chat replies left today (`null` when the server sent no counts).
  final int? turnsLeft;

  /// The server's error text ([TalkPhase.error] after a send).
  final String? failure;

  /// A local problem ([TalkPhase.error] without a send).
  final TalkProblem? problem;

  /// Retry stays disabled this long (AI busy, one reply at a time).
  final int? retryAfterSeconds;

  /// [TalkPhase.limit]: when replies start again (UTC).
  final DateTime? limitResetsAt;

  /// [TalkPhase.permission]: only Settings can change it.
  final bool permanentlyDenied;
  final TalkUnavailable? unavailable;

  /// Set once when Talk closes itself.
  final TalkExit? exit;

  /// Show "N turns left" (5 or fewer, but not 0: that is [TalkPhase.limit]).
  bool get lowOnTurns {
    final left = turnsLeft;
    return left != null && left > 0 && left <= TalkViewModel.lowTurns;
  }

  TalkState _to(
    TalkPhase phase, {
    String? transcript,
    String? failure,
    TalkProblem? problem,
    int? retryAfterSeconds,
    DateTime? limitResetsAt,
    bool permanentlyDenied = false,
    TalkUnavailable? unavailable,
  }) => TalkState(
    phase: phase,
    transcript: transcript ?? this.transcript,
    turnsLeft: turnsLeft,
    failure: failure,
    problem: problem,
    retryAfterSeconds: retryAfterSeconds,
    limitResetsAt: limitResetsAt,
    permanentlyDenied: permanentlyDenied,
    unavailable: unavailable,
    exit: exit,
  );

  TalkState _copy({
    String? transcript,
    int? turnsLeft,
    bool clearTurnsLeft = false,
    TalkExit? exit,
  }) => TalkState(
    phase: phase,
    transcript: transcript ?? this.transcript,
    turnsLeft: clearTurnsLeft ? null : turnsLeft ?? this.turnsLeft,
    failure: failure,
    problem: problem,
    retryAfterSeconds: retryAfterSeconds,
    limitResetsAt: limitResetsAt,
    permanentlyDenied: permanentlyDenied,
    unavailable: unavailable,
    exit: exit ?? this.exit,
  );

  @override
  String toString() =>
      'TalkState(phase: ${phase.name}, turnsLeft: $turnsLeft, '
      'problem: ${problem?.name}, exit: ${exit?.name})';
}

/// Talk mode for one conversation (spec 011): listen, send through
/// [ChatViewModel.send] (the same path as typed text), read the streamed
/// reply aloud sentence by sentence, listen again.
///
/// One generation token, [_turn], is bumped by every transition that cancels
/// work (tap, Stop, error, limit, background, dispose); every async
/// continuation checks it and `ref.mounted`, so nothing is spoken or opened
/// after a cancel. The microphone is never open while speech plays.
///
/// A tap stops the voice, not the stream: the server stores the full reply
/// (a cancelled stream stores nothing), and the next question is sent once
/// that reply has finished. Content is never logged.
class TalkViewModel extends Notifier<TalkState> {
  TalkViewModel(this.conversationId);

  final String conversationId;

  /// The mic opens again at least this long after a reply or an empty
  /// result (no tight loop on a recognizer that returns at once).
  static const Duration micGap = Duration(seconds: 1);

  /// The Retry-After countdown on the error view ticks once a second.
  static const Duration countdownTick = Duration(seconds: 1);

  /// How long to wait for the final words after the mic closes.
  static const Duration finalizeTimeout = Duration(seconds: 3);

  /// One listening session never runs longer than this.
  static const Duration maxListening = Duration(seconds: 75);

  /// Turns per Talk session, then it ends.
  static const int maxTurns = 20;

  /// Sentences waiting to be spoken; beyond this the text only shows.
  static const int maxQueued = 8;

  /// "N turns left" shows from here down.
  static const int lowTurns = 5;

  late SpeechInput _input;
  late SpeechOutput _output;

  /// The reply of the current (or last) turn, as it arrives. Kept after the
  /// turn ends (the chat clears its own copy).
  ValueListenable<String> get reply => _reply;
  final ValueNotifier<String> _reply = ValueNotifier('');

  /// Whether [reply] has text: changes twice per turn, not per delta.
  ValueListenable<bool> get hasReply => _hasReply;
  final ValueNotifier<bool> _hasReply = ValueNotifier(false);

  void _setReply(String text) {
    _reply.value = text;
    _hasReply.value = text.isNotEmpty;
  }

  ValueListenable<String>? _replySource;

  int _turn = 0;
  bool _started = false;

  // Microphone.
  int _mic = 0;
  bool _micOpen = false;
  StreamSubscription<SpeechEvent>? _session;
  Timer? _micTimer;
  Timer? _gap;

  /// Runs while the server's Retry-After has not passed: Retry waits.
  Timer? _retryWait;
  int _empties = 0;

  /// Mic sessions opened (tests: at most one per [micGap]).
  @visibleForTesting
  int micOpens = 0;

  // Turns.
  int _turns = 0;
  Completer<void>? _chatIdle;
  String? _localId;
  String? _retryLocalId;

  // Speech.
  final SentenceSegmenter _segmenter = SentenceSegmenter();
  final Queue<String> _queue = Queue();
  int _voiced = -1;
  int _fed = 0;
  bool _speaking = false;
  bool _streamDone = false;

  @override
  TalkState build() {
    _input = ref.read(speechInputProvider);
    _output = ref.read(speechOutputProvider);
    // Keeps the conversation alive while Talk is open (also when opened
    // directly, without the chat below it).
    ref.listen(chatViewModelProvider(conversationId), _onChat);
    ref.listen(usageProvider, (_, next) => _onUsage(next.value));
    ref.onDispose(_onDispose);
    return TalkState(turnsLeft: _turnsLeftOf(ref.read(usageProvider).value));
  }

  ChatViewModel get _chat =>
      ref.read(chatViewModelProvider(conversationId).notifier);

  ChatState? get _chatState =>
      ref.read(chatViewModelProvider(conversationId)).value;

  bool _live(int token) => ref.mounted && token == _turn;

  static int? _turnsLeftOf(Usage? usage) {
    final chat = usage?.chat;
    if (chat == null) return null;
    return math.max(0, chat.limit - chat.used);
  }

  bool get _usedUp => _turnsLeftOf(ref.read(usageProvider).value) == 0;

  /// A transcript worth sending: at least 2 words or 3 letters (spec D4).
  static bool isUtterance(String text) {
    final content = text.trim();
    if (content.isEmpty) return false;
    final words = content
        .split(RegExp(r'\s+'))
        .where((w) => RegExp(r'[\p{L}\p{N}]', unicode: true).hasMatch(w))
        .length;
    final letters = RegExp(r'\p{L}', unicode: true).allMatches(content).length;
    return words >= 2 || letters >= 3;
  }

  // ---- checking ----

  /// Runs the checks, then opens the mic without a further tap. Called by
  /// the screen after its first frame.
  Future<void> start() async {
    if (_started) return;
    _started = true;
    final token = _turn;
    try {
      await ref.read(chatViewModelProvider(conversationId).future);
    } on Object {
      if (_live(token)) _toError(problem: TalkProblem.notLoaded);
      return;
    }
    if (!_live(token)) return;
    final source = _chat.replyText;
    if (!identical(source, _replySource)) {
      _replySource?.removeListener(_onReplyText);
      _replySource = source..addListener(_onReplyText);
    }
    if (_usedUp) return _toLimit();
    if (!await _output.isAvailable) {
      if (_live(token)) _toUnavailable(TalkUnavailable.speechEngine);
      return;
    }
    if (!_live(token)) return;
    await _checkPermission(token);
  }

  Future<void> _checkPermission(int token) async {
    final permission = await _input.permission();
    if (!_live(token)) return;
    switch (permission) {
      case SpeechPermission.granted:
        await _initialize(token);
      case SpeechPermission.denied:
        state = state._to(TalkPhase.rationale);
      case SpeechPermission.permanentlyDenied:
        state = state._to(TalkPhase.permission, permanentlyDenied: true);
    }
  }

  /// The rationale's answer: "Continue" asks the OS, "Not now" goes back.
  Future<void> onRationaleResult({required bool accepted}) async {
    if (state.phase != TalkPhase.rationale) return;
    if (!accepted) return _exit(TalkExit.notNow);
    await _initialize(_turn);
  }

  /// "Try again" after the OS prompt was refused (not permanently).
  Future<void> requestPermissionAgain() async {
    if (state.phase != TalkPhase.permission || state.permanentlyDenied) return;
    await _initialize(++_turn);
  }

  Future<void> _initialize(int token) async {
    state = state._to(TalkPhase.checking);
    final availability = await _input.initialize();
    if (!_live(token)) return;
    switch (availability) {
      case SpeechAvailability.available:
        await _openMic(token);
      case SpeechAvailability.permissionDenied:
        state = state._to(TalkPhase.permission);
      case SpeechAvailability.permissionPermanentlyDenied:
        state = state._to(TalkPhase.permission, permanentlyDenied: true);
      case SpeechAvailability.unavailable:
        _toUnavailable(TalkUnavailable.recognizer);
    }
  }

  /// "Open settings" on the permanently-denied view.
  Future<void> openSettings() => ref.read(appSettingsOpenerProvider).open();

  // ---- listening ----

  void _scheduleMic() {
    final token = _turn;
    _gap?.cancel();
    _gap = Timer(micGap, () => unawaited(_openMic(token)));
  }

  Future<void> _openMic(int token) async {
    if (!_live(token)) return;
    _gap?.cancel();
    _gap = null;
    if (_turns >= maxTurns) return _exit(TalkExit.turnCap);
    if (_usedUp) return _toLimit();
    _closeSession();
    state = state._to(TalkPhase.listening, transcript: '');
    // Never listen while speaking (also covers a slow engine stop).
    await _output.stop();
    if (!_live(token) || state.phase != TalkPhase.listening) return;
    final mic = ++_mic;
    _micOpen = true;
    micOpens++;
    _session = _input.listen().listen(
      (event) => _onSpeech(mic, event),
      onDone: () => _onFinal(mic, state.transcript),
      onError: (Object _) => _recognizerFailed(mic, SpeechErrorKind.other),
    );
    _micTimer = Timer(maxListening, () {
      if (_micOpen && mic == _mic) unawaited(_input.stop());
    });
  }

  void _onSpeech(int mic, SpeechEvent event) {
    if (!_micOpen || mic != _mic || !ref.mounted) return;
    switch (event) {
      case SpeechPartial(:final text):
        state = state._copy(transcript: text);
      case SpeechFinal(:final text):
        _onFinal(mic, text);
      case SpeechStopped():
        _micTimer?.cancel();
        _micTimer = Timer(
          finalizeTimeout,
          () => _onFinal(mic, state.transcript),
        );
      case SpeechError(:final kind):
        switch (kind) {
          case SpeechErrorKind.noSpeech:
            // Words heard before the timeout are kept.
            _onFinal(mic, state.transcript);
          case SpeechErrorKind.unavailable:
            _releaseMic();
            _toUnavailable(TalkUnavailable.recognizer);
          case SpeechErrorKind.networkRequired || SpeechErrorKind.other:
            _recognizerFailed(mic, kind);
        }
      case SpeechEnded():
        _onFinal(mic, state.transcript);
    }
  }

  void _onFinal(int mic, String text) {
    if (!_micOpen || mic != _mic || !ref.mounted) return;
    _releaseMic();
    final content = text.trim();
    if (!isUtterance(content)) return _onEmpty();
    if (!MessageRules.canSend(content)) {
      return _toError(problem: TalkProblem.tooLong);
    }
    _empties = 0;
    unawaited(_sendTurn(content));
  }

  void _onEmpty() {
    _empties++;
    if (_empties >= 2) return _exit(TalkExit.silence);
    state = state._copy(transcript: '');
    _scheduleMic();
  }

  void _recognizerFailed(int mic, SpeechErrorKind kind) {
    if (mic != _mic || !ref.mounted) return;
    _releaseMic();
    _toError(
      problem: kind == SpeechErrorKind.networkRequired
          ? TalkProblem.networkRequired
          : TalkProblem.recognizerFailed,
    );
  }

  /// Ends the listening session; the recognizer is cancelled so the mic is
  /// never left open.
  void _releaseMic() {
    if (_closeSession()) unawaited(_input.cancel());
  }

  /// `true` when a session was open.
  bool _closeSession() {
    final wasOpen = _micOpen;
    _micOpen = false;
    _micTimer?.cancel();
    _micTimer = null;
    final session = _session;
    _session = null;
    if (session != null) unawaited(session.cancel());
    return wasOpen;
  }

  // ---- sending ----

  Future<void> _sendTurn(String content) async {
    final token = _turn;
    if (_turns >= maxTurns) return _exit(TalkExit.turnCap);
    if (_usedUp) return _toLimit();
    if (_chatState?.awaitingReply ?? false) {
      // An interrupted reply is still arriving: one reply at a time.
      state = state._to(TalkPhase.finishing, transcript: content);
      await _untilChatIdle();
      if (!_live(token)) return;
      if (_usedUp) return _toLimit();
    }
    _turns++;
    await _deliver(token, content, (chat) => chat.send(content));
  }

  Future<void> _deliver(
    int token,
    String content,
    Future<bool> Function(ChatViewModel chat) start,
  ) async {
    _voiced = token;
    _fed = 0;
    _streamDone = false;
    _segmenter.reset();
    _queue.clear();
    _setReply('');
    state = state._to(TalkPhase.thinking, transcript: content);
    final sending = start(_chat);
    // The pending entry is added before the first await of the send.
    final localId = _localId = _pendingId(content);
    final sent = await sending;
    if (!ref.mounted) return;
    _onTurnEnded(token, sent, localId);
  }

  /// Completes when no reply is pending in the chat (the server's own
  /// deadline bounds the wait).
  Future<void> _untilChatIdle() {
    if (!(_chatState?.awaitingReply ?? false)) return Future.value();
    return (_chatIdle ??= Completer<void>()).future;
  }

  String? _pendingId(String content) {
    final pending = _chatState?.pending ?? const <PendingMessage>[];
    for (final p in pending.reversed) {
      if (!p.failed && p.content == content) return p.localId;
    }
    return null;
  }

  void _onTurnEnded(int token, bool sent, String? localId) {
    // Interrupted, stopped or left: the chat shows how the turn ended.
    if (!_live(token)) return;
    final chat = _chatState;
    PendingMessage? failed;
    for (final p in chat?.pending ?? const <PendingMessage>[]) {
      if (p.localId == localId && p.failed) failed = p;
    }
    if (failed != null) return _onFailed(failed);
    if (!sent || chat == null) {
      return _toError(failure: ApiErrorCodes.genericMessage);
    }
    final stored = chat.messages.isEmpty ? null : chat.messages.last;
    if (stored != null && !stored.isUser && !stored.isImage) {
      final text = stored.content;
      // The stored reply may hold a tail no delta carried.
      if (text.length > _fed && text.startsWith(_reply.value)) {
        final rest = text.substring(_fed);
        _fed = text.length;
        _speakDelta(token, rest);
      }
      _setReply(text);
    }
    _streamDone = true;
    for (final sentence in _segmenter.flush()) {
      _enqueue(sentence);
      _pump();
    }
    _maybeTurnDone();
  }

  void _onFailed(PendingMessage failed) {
    if (failed.limitReached && !failed.imageLimit) {
      return _toLimit(resetsAt: failed.limitResetsAt);
    }
    _retryLocalId = failed.localId;
    _toError(
      failure: failed.failure,
      retryAfterSeconds: failed.retryAfterSeconds,
    );
    _retryWait?.cancel();
    final wait = failed.retryAfterSeconds;
    _retryWait = wait == null || wait <= 0
        ? null
        : Timer(Duration(seconds: wait), () => _retryWait = null);
  }

  /// Retry on the error view: a failed send goes again with the same text
  /// and `clientMessageId` (never a duplicate); a recognizer problem listens
  /// again; a conversation that did not load is loaded again.
  Future<void> retry() async {
    if (state.phase != TalkPhase.error) return;
    // The view counts the wait down; the model holds it too.
    if (_retryWait?.isActive ?? false) return;
    if (state.problem == TalkProblem.notLoaded) {
      _started = false;
      state = state._to(TalkPhase.checking);
      return start();
    }
    final localId = _retryLocalId;
    _retryLocalId = null;
    PendingMessage? failed;
    for (final p in _chatState?.pending ?? const <PendingMessage>[]) {
      if (p.localId == localId && p.failed) failed = p;
    }
    final token = ++_turn;
    if (failed == null) return _openMic(token);
    if (_usedUp) return _toLimit();
    await _deliver(token, failed.content, (chat) async {
      await chat.retrySend(failed!.localId);
      return true;
    });
  }

  // ---- the reply, spoken ----

  void _onReplyText() {
    final source = _replySource;
    if (source == null || !ref.mounted) return;
    final value = source.value;
    // Cleared by the chat at the end of a turn: keep showing ours.
    if (value.isEmpty) return;
    // Also after a tap: the text keeps filling in, silently.
    _setReply(value);
    if (_voiced != _turn || value.length <= _fed) return;
    final delta = value.substring(_fed);
    _fed = value.length;
    _speakDelta(_turn, delta);
  }

  void _speakDelta(int token, String delta) {
    if (!_live(token)) return;
    if (state.phase == TalkPhase.thinking) {
      state = state._to(TalkPhase.speaking);
    }
    for (final sentence in _segmenter.add(delta)) {
      _enqueue(sentence);
      _pump();
    }
  }

  void _enqueue(String sentence) {
    final text = speakableText(sentence);
    if (text.isEmpty || _queue.length >= maxQueued) return;
    _queue.add(text);
  }

  void _pump() {
    final token = _turn;
    if (_speaking || _queue.isEmpty || !ref.mounted) return;
    if (state.phase != TalkPhase.speaking) return;
    final sentence = _queue.removeFirst();
    _speaking = true;
    unawaited(
      _output
          .speak(sentence)
          .then<void>(
            (_) => _spoken(token),
            onError: (_) {
              _spoken(token);
            },
          ),
    );
  }

  void _spoken(int token) {
    // A tap, Stop or error already reset the queue for a newer turn.
    if (!_live(token)) return;
    _speaking = false;
    _pump();
    _maybeTurnDone();
  }

  void _maybeTurnDone() {
    if (!_streamDone || _speaking || _queue.isNotEmpty) return;
    if (!state.phase.interruptible) return;
    _streamDone = false;
    _scheduleMic();
  }

  /// Stops the voice now and forgets what was not spoken yet.
  void _silence() {
    _gap?.cancel();
    _gap = null;
    _queue.clear();
    _segmenter.reset();
    _speaking = false;
    _streamDone = false;
    unawaited(_output.stop());
  }

  // ---- user actions ----

  /// A tap on the Talk view while thinking or speaking: the voice stops at
  /// once and the mic opens. The reply keeps arriving and is stored.
  void interrupt() {
    if (!state.phase.interruptible || state.exit != null) return;
    final token = ++_turn;
    _silence();
    _empties = 0;
    unawaited(_openMic(token));
  }

  /// Stop, Back to chat, or leaving the route: ends the loop.
  void stop() => _exit(TalkExit.stopped);

  /// "Type instead" on the unavailable view.
  void typeInstead() => _exit(TalkExit.typeInstead);

  /// Leaving the foreground ends the loop (no audio while Voxa is not in
  /// front); coming back re-checks a permission changed in Settings.
  void onLifecycleChanged(AppLifecycleState lifecycle) {
    switch (lifecycle) {
      case AppLifecycleState.resumed:
        if (state.phase == TalkPhase.permission && state.exit == null) {
          final token = ++_turn;
          state = state._to(TalkPhase.checking);
          unawaited(_checkPermission(token));
        }
      case AppLifecycleState.inactive ||
          AppLifecycleState.hidden ||
          AppLifecycleState.paused ||
          AppLifecycleState.detached:
        if (state.phase.inLoop) _exit(TalkExit.background);
    }
  }

  // ---- transitions ----

  void _onChat(AsyncValue<ChatState>? previous, AsyncValue<ChatState> next) {
    final chat = next.value;
    if (chat == null) return;
    if (!chat.awaitingReply) {
      final idle = _chatIdle;
      _chatIdle = null;
      if (idle != null && !idle.isCompleted) idle.complete();
    }
    if (state.exit != null) return;
    if (chat.gone) return _exit(TalkExit.gone);
    final localId = _localId;
    if (localId == null || !state.phase.inLoop) return;
    for (final p in chat.pending) {
      // An image request: the chat shows its progress and the image.
      if (p.localId == localId && p.creatingImage) return _exit(TalkExit.image);
    }
  }

  void _onUsage(Usage? usage) {
    final left = _turnsLeftOf(usage);
    if (left == state.turnsLeft) return;
    state = left == null
        ? state._copy(clearTurnsLeft: true)
        : state._copy(turnsLeft: left);
  }

  void _shutdown() {
    _releaseMic();
    _silence();
  }

  void _toError({
    String? failure,
    TalkProblem? problem,
    int? retryAfterSeconds,
  }) {
    _turn++;
    _shutdown();
    state = state._to(
      TalkPhase.error,
      failure: failure,
      problem: problem,
      retryAfterSeconds: retryAfterSeconds,
    );
  }

  void _toLimit({DateTime? resetsAt}) {
    _turn++;
    _shutdown();
    final usage = ref.read(usageProvider).value;
    state = state._to(
      TalkPhase.limit,
      limitResetsAt:
          resetsAt ??
          usage?.resetsAt ??
          nextUtcMidnight(ref.read(clockProvider)()),
    );
  }

  void _toUnavailable(TalkUnavailable reason) {
    _turn++;
    _shutdown();
    state = state._to(TalkPhase.unavailable, unavailable: reason);
  }

  void _exit(TalkExit reason) {
    if (state.exit != null) return;
    _turn++;
    _shutdown();
    state = state._copy(exit: reason);
  }

  void _onDispose() {
    _turn++;
    _releaseMic();
    _gap?.cancel();
    _retryWait?.cancel();
    _queue.clear();
    unawaited(_output.stop());
    _replySource?.removeListener(_onReplyText);
    _replySource = null;
  }
}

/// Whether the device can read replies aloud: Talk is offered only then
/// (without a speech engine the chat stays text only).
final speechEngineAvailableProvider = FutureProvider.autoDispose<bool>(
  (ref) => ref.read(speechOutputProvider).isAvailable,
);

/// One per open Talk view; disposed when it closes, which stops the mic and
/// speech. The chat's stream is not cancelled by it.
final talkViewModelProvider = NotifierProvider.autoDispose
    .family<TalkViewModel, TalkState, String>(TalkViewModel.new);

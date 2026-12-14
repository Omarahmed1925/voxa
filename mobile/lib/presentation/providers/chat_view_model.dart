import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/error/error_reporting.dart';
import 'package:voxa/core/validation/message_rules.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/message.dart';
import 'package:voxa/domain/models/message_page.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/providers/conversations_view_model.dart'
    show LoadMoreStatus;
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/feature_flags_view_model.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';

export 'package:voxa/presentation/providers/conversations_view_model.dart'
    show LoadMoreStatus;

/// Where an unsent turn is.
enum PendingPhase {
  /// Sent; no reply text yet (the thinking indicator shows).
  sending,

  /// Reply text is arriving (the live bubble shows).
  streaming,

  /// The assistant is creating an image ("Creating your image" shows). Up to
  /// about a minute; heartbeats keep the stream open meanwhile.
  creatingImage,

  /// Failed: nothing was stored. Retry or Discard.
  failed,
}

/// A user message that is not stored yet: sending, streaming its reply, or
/// failed with a Retry. Failed messages and partial replies live only in
/// memory and are gone when the screen closes.
class PendingMessage {
  const PendingMessage({
    required this.localId,
    required this.content,
    this.clientMessageId = '',
    this.phase = PendingPhase.sending,
    this.failure,
    this.partialReply,
    this.retryAfterSeconds,
    this.limitResetsAt,
    this.limitKind,
  });

  final String localId;
  final String content;

  /// Sent with every attempt of this turn, so a retry of a send whose reply
  /// was stored but lost returns the stored turn (never a duplicate).
  final String clientMessageId;

  final PendingPhase phase;

  /// `null` unless failed; the text to show once it failed.
  final String? failure;

  /// The reply text that arrived before a mid-stream failure (shown, never
  /// stored); `null` when it failed before any text.
  final String? partialReply;

  /// AI busy with a server hint, or one of our short limits (one reply at a
  /// time, an image in progress): Retry stays disabled this long.
  final int? retryAfterSeconds;

  /// The daily limit was reached: when it resets (UTC). Retry stays disabled
  /// until then; the text is kept.
  final DateTime? limitResetsAt;

  /// Which daily limit: [ApiErrorCodes.limitChat] or
  /// [ApiErrorCodes.limitImage] (`null` if the server did not say).
  final String? limitKind;

  /// Failed on the daily limit (a calm note, not an error).
  bool get limitReached => limitResetsAt != null;

  bool get imageLimit => limitKind == ApiErrorCodes.limitImage;

  bool get failed => failure != null;

  bool get streaming => phase == PendingPhase.streaming;

  bool get creatingImage => phase == PendingPhase.creatingImage;

  /// The assistant side of this turn is on screen: live or interrupted.
  bool get hasReply => streaming || (failed && partialReply != null);

  @override
  String toString() =>
      'PendingMessage(localId: $localId, phase: ${phase.name})';
}

/// One row of the chat list (chronological).
sealed class ChatEntry {
  const ChatEntry();
}

class StoredEntry extends ChatEntry {
  const StoredEntry(this.message);
  final Message message;
}

/// The user's side of an unsent turn.
class PendingEntry extends ChatEntry {
  const PendingEntry(this.pending);
  final PendingMessage pending;
}

/// The assistant's side of an unsent turn: the live bubble while streaming,
/// or the partial text of an interrupted reply.
class ReplyEntry extends ChatEntry {
  const ReplyEntry(this.pending);
  final PendingMessage pending;
}

class ChatState {
  const ChatState({
    required this.messages,
    required this.hasMore,
    this.pending = const [],
    this.loadOlder = LoadMoreStatus.idle,
    this.gone = false,
  });

  /// Stored messages, chronological (oldest first).
  final List<Message> messages;

  /// Optimistic user messages, in send order, shown after [messages].
  final List<PendingMessage> pending;

  /// Older stored messages exist on the server.
  final bool hasMore;
  final LoadMoreStatus loadOlder;

  /// The conversation was deleted (404): the screen toasts and pops.
  final bool gone;

  /// A reply is pending: one request in flight per conversation.
  bool get awaitingReply => pending.any((p) => !p.failed);

  /// Reply text is arriving (the thinking indicator gives way to the bubble).
  bool get streaming => pending.any((p) => p.streaming);

  /// An image is being created (the image placeholder replaces the dots).
  bool get creatingImage => pending.any((p) => p.creatingImage);

  bool get isEmpty => messages.isEmpty && pending.isEmpty;

  List<ChatEntry> get entries => [
    for (final m in messages) StoredEntry(m),
    for (final p in pending) ...[
      PendingEntry(p),
      if (p.hasReply) ReplyEntry(p),
    ],
  ];

  ChatState copyWith({
    List<Message>? messages,
    List<PendingMessage>? pending,
    bool? hasMore,
    LoadMoreStatus? loadOlder,
    bool? gone,
  }) => ChatState(
    messages: messages ?? this.messages,
    pending: pending ?? this.pending,
    hasMore: hasMore ?? this.hasMore,
    loadOlder: loadOlder ?? this.loadOlder,
    gone: gone ?? this.gone,
  );
}

/// The Assistant screen's state for one conversation: history (keyset paged
/// upward) and sending with an optimistic user bubble and a streamed reply.
/// Content is never logged. The server stores a turn only when its reply is
/// complete, so Retry resends the same text (and `clientMessageId`) without
/// creating a duplicate.
///
/// The live reply text is in [replyText], not in [ChatState]: deltas update
/// only the widget that listens to it, never the list or the composer.
/// [ChatState] changes once when the first text arrives and once at the end.
class ChatViewModel extends AsyncNotifier<ChatState> {
  ChatViewModel(this.conversationId);

  final String conversationId;
  int _localIds = 0;

  /// The reply arriving now (empty between turns). Many deltas within one
  /// frame cost one rebuild of the listening bubble.
  ValueListenable<String> get replyText => _replyText;
  final ValueNotifier<String> _replyText = ValueNotifier('');
  final StringBuffer _reply = StringBuffer();
  StreamSubscription<ChatStreamEvent>? _stream;
  Completer<void>? _turnEnded;

  void _endTurn() {
    final ended = _turnEnded;
    _turnEnded = null;
    if (ended != null && !ended.isCompleted) ended.complete();
  }

  @override
  Future<ChatState> build() async {
    // Leaving the screen cancels the request (the server stores nothing).
    // [_replyText] is not disposed here: this also runs on a rebuild, which
    // keeps the notifier; its listeners are widgets that remove themselves.
    ref.onDispose(() {
      unawaited(_stream?.cancel());
      _stream = null;
      _endTurn();
    });
    try {
      return _fromPage(await _page(null));
    } on ServerException catch (e) {
      if (_isGone(e)) return _goneState;
      rethrow;
    }
  }

  static const _goneState = ChatState(messages: [], hasMore: false, gone: true);

  ChatState _fromPage(MessagePage page) =>
      ChatState(messages: page.items, hasMore: page.hasMore);

  Future<MessagePage> _page(String? before) => ref
      .read(getMessagesUseCaseProvider)
      .invoke(conversationId, before: before, size: MessageRules.pageSize);

  /// The full-screen error's Retry.
  Future<void> retry() async {
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () async => _fromPage(await _page(null)),
    );
    if (ref.mounted) state = _markGone(result);
  }

  AsyncValue<ChatState> _markGone(AsyncValue<ChatState> result) {
    final error = result.error;
    if (_isGone(error)) {
      return const AsyncData(_goneState);
    }
    return result;
  }

  static bool _isGone(Object? error) =>
      error is ServerException &&
      error.code == ApiErrorCodes.conversationNotFound;

  /// Loads the page before the oldest message held. No-op while loading, when
  /// there is nothing older, or after a failure until [retryLoadOlder].
  Future<void> loadOlder({bool force = false}) async {
    final current = state.value;
    if (current == null ||
        !current.hasMore ||
        current.messages.isEmpty ||
        current.loadOlder == LoadMoreStatus.loading ||
        (current.loadOlder == LoadMoreStatus.error && !force)) {
      return;
    }
    _update((s) => s.copyWith(loadOlder: LoadMoreStatus.loading));
    try {
      final page = await _page(current.messages.first.id);
      if (!ref.mounted) return;
      _update((s) {
        final known = {for (final m in s.messages) m.id};
        return s.copyWith(
          messages: [
            for (final m in page.items)
              if (!known.contains(m.id)) m,
            ...s.messages,
          ],
          hasMore: page.hasMore,
          loadOlder: LoadMoreStatus.idle,
        );
      });
    } on AppException catch (e) {
      if (!ref.mounted) return;
      if (_isGone(e)) {
        _update((s) => s.copyWith(gone: true));
      } else {
        _update((s) => s.copyWith(loadOlder: LoadMoreStatus.error));
      }
    }
  }

  Future<void> retryLoadOlder() => loadOlder(force: true);

  /// Sends [text] (trimmed). Returns `false` when it was not sent: blank,
  /// too long, or a reply is already pending. Otherwise completes when the
  /// turn has ended (stored or failed).
  Future<bool> send(String text) async {
    final current = state.value;
    final content = text.trim();
    if (current == null ||
        current.awaitingReply ||
        !MessageRules.canSend(content)) {
      return false;
    }
    final pending = PendingMessage(
      localId: 'local-${++_localIds}',
      content: content,
      clientMessageId: ref.read(clientMessageIdProvider)(),
    );
    _update((s) => s.copyWith(pending: [...s.pending, pending]));
    await _deliver(pending);
    return true;
  }

  /// Resends a failed message: the same text and `clientMessageId`. Any
  /// partial reply is replaced by the new attempt.
  Future<void> retrySend(String localId) async {
    final current = state.value;
    if (current == null || current.awaitingReply) return;
    final failed = current.pending.where((p) => p.localId == localId);
    if (failed.isEmpty) return;
    final again = PendingMessage(
      localId: localId,
      content: failed.first.content,
      clientMessageId: failed.first.clientMessageId,
    );
    _replace(again);
    await _deliver(again);
  }

  /// The user reported this assistant message (spec 010): it is hidden from
  /// now on, as the server will say on the next load.
  void markReported(String messageId) {
    _update(
      (s) => s.copyWith(
        messages: [
          for (final m in s.messages)
            m.id == messageId ? m.copyWith(reported: true) : m,
        ],
      ),
    );
  }

  /// Drops a failed message and its partial reply (neither was stored).
  void discard(String localId) {
    _update(
      (s) => s.copyWith(
        pending: [
          for (final p in s.pending)
            if (p.localId != localId) p,
        ],
      ),
    );
  }

  Future<void> _deliver(PendingMessage pending) {
    _reply.clear();
    _replyText.value = '';
    final ended = _turnEnded = Completer<void>();
    late final StreamSubscription<ChatStreamEvent> subscription;
    // The turn ends on the terminal event (done or failed), not when the
    // stream closes: closing the response may finish later.
    void finish() {
      unawaited(subscription.cancel());
      if (identical(_stream, subscription)) _stream = null;
      if (identical(_turnEnded, ended)) _turnEnded = null;
      if (!ended.isCompleted) ended.complete();
    }

    subscription = _stream = ref
        .read(streamMessageUseCaseProvider)
        .invoke(
          conversationId,
          pending.content,
          clientMessageId: pending.clientMessageId,
        )
        .listen(
          (event) {
            if (!ref.mounted) return;
            switch (event) {
              case ChatStreamDelta(:final text):
                _onDelta(pending, text);
              case ChatStreamImagePending():
                _onImagePending(pending);
              case ChatStreamDone(:final exchange):
                _onDone(pending, exchange);
                finish();
              case ChatStreamFailed(:final error):
                _onFailed(pending, error);
                finish();
            }
          },
          onDone: () {
            // Closed without a terminal event (the data source always sends
            // one; defensive).
            if (!ended.isCompleted && ref.mounted) {
              ErrorReporting.genericFallback('chat stream ended early', null);
              _onFailed(
                pending,
                const NetworkException(message: ApiErrorCodes.genericMessage),
              );
            }
            finish();
          },
          cancelOnError: true,
          onError: (Object error) {
            // The data source never emits errors; end the turn regardless.
            ErrorReporting.genericFallback('chat stream error', error);
            if (ref.mounted) {
              _onFailed(
                pending,
                const UnexpectedException(
                  message: ApiErrorCodes.genericMessage,
                ),
              );
            }
            finish();
          },
        );
    return ended.future;
  }

  void _onDelta(PendingMessage pending, String text) {
    _reply.write(text);
    _replyText.value = _reply.toString();
    final current = _pending(pending.localId);
    if (current != null && current.phase == PendingPhase.sending) {
      // The one state change of a stream: the thinking dots give way.
      _replace(
        PendingMessage(
          localId: pending.localId,
          content: pending.content,
          clientMessageId: pending.clientMessageId,
          phase: PendingPhase.streaming,
        ),
      );
    }
  }

  void _onImagePending(PendingMessage pending) {
    final current = _pending(pending.localId);
    if (current == null || current.phase != PendingPhase.sending) return;
    _replace(
      PendingMessage(
        localId: pending.localId,
        content: pending.content,
        clientMessageId: pending.clientMessageId,
        phase: PendingPhase.creatingImage,
      ),
    );
  }

  void _onDone(PendingMessage pending, ChatExchange exchange) {
    _update((s) {
      final known = {for (final m in s.messages) m.id};
      return s.copyWith(
        messages: [
          ...s.messages,
          for (final m in [exchange.userMessage, exchange.assistantMessage])
            if (!known.contains(m.id)) m,
        ],
        pending: [
          for (final p in s.pending)
            if (p.localId != pending.localId) p,
        ],
      );
    });
    _reply.clear();
    _replyText.value = '';
    // A counted action (also a replay): the Profile's counts stay true.
    ref.read(usageProvider.notifier).countedActionFinished();
  }

  void _onFailed(PendingMessage pending, AppException error) {
    final partial = _reply.isEmpty ? null : _reply.toString();
    _reply.clear();
    _replyText.value = '';
    if (_isGone(error)) {
      _update((s) => s.copyWith(gone: true));
      return;
    }
    final code = error is ServerException ? error.code : null;
    if (code == ApiErrorCodes.aiConsentRequired) {
      // Asked again (e.g. a new consent text): the open chat is replaced by
      // the consent screen (AssistantScreen listens), which reopens it after
      // "Agree". The failed message was never stored, so it is gone then and
      // is typed again.
      ref.read(authStateProvider.notifier).aiConsentRequired();
    }
    final busy =
        code == ApiErrorCodes.aiProviderBusy ||
        code == ApiErrorCodes.tooManyStreams ||
        code == ApiErrorCodes.imageInProgress;
    final limit = error is ServerException && error.isDailyLimit ? error : null;
    // Whether or not anything was counted, the counts are read again.
    ref.read(usageProvider.notifier).countedActionFinished();
    if (code == ApiErrorCodes.imageGenerationDisabled) {
      // The server turned images off: hide image UI until it says otherwise.
      unawaited(ref.read(featureFlagsProvider.notifier).refresh());
    }
    final wasImage = _pending(pending.localId)?.creatingImage ?? false;
    _replace(
      PendingMessage(
        localId: pending.localId,
        content: pending.content,
        clientMessageId: pending.clientMessageId,
        phase: PendingPhase.failed,
        // A blocked or empty image is an AI error: say what failed.
        failure: wasImage && code == ApiErrorCodes.aiProviderError
            ? ApiErrorCodes.imageFailedMessage
            : error.message,
        partialReply: partial,
        retryAfterSeconds: busy && error is ServerException
            ? error.retryAfterSeconds
            : null,
        limitResetsAt: limit == null ? null : _resetsAt(limit),
        limitKind: limit?.limitKind,
      ),
    );
  }

  DateTime _resetsAt(ServerException limit) {
    final now = ref.read(clockProvider)();
    final wait = limit.retryAfterSeconds;
    return limit.resetsAt ??
        (wait == null ? nextUtcMidnight(now) : now.add(Duration(seconds: wait)))
            .toUtc();
  }

  PendingMessage? _pending(String localId) {
    for (final p in state.value?.pending ?? const <PendingMessage>[]) {
      if (p.localId == localId) return p;
    }
    return null;
  }

  void _replace(PendingMessage next) {
    _update(
      (s) => s.copyWith(
        pending: [
          for (final p in s.pending) p.localId == next.localId ? next : p,
        ],
      ),
    );
  }

  void _update(ChatState Function(ChatState) change) {
    final current = state.value;
    if (current != null) state = AsyncData(change(current));
  }
}

/// One per open conversation; disposed when the screen closes, so failed
/// (unsent) messages do not survive leaving the screen.
final chatViewModelProvider = AsyncNotifierProvider.autoDispose
    .family<ChatViewModel, ChatState, String>(ChatViewModel.new);

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/validation/message_rules.dart';
import 'package:voxa/domain/models/message.dart';
import 'package:voxa/domain/models/message_page.dart';
import 'package:voxa/presentation/providers/conversations_view_model.dart'
    show LoadMoreStatus;

export 'package:voxa/presentation/providers/conversations_view_model.dart'
    show LoadMoreStatus;

/// A user message that is not stored yet: sending, or failed with a Retry.
/// Failed messages live only in memory and are gone when the screen closes.
class PendingMessage {
  const PendingMessage({
    required this.localId,
    required this.content,
    this.failure,
  });

  final String localId;
  final String content;

  /// `null` while sending; the text to show once it failed.
  final String? failure;

  bool get failed => failure != null;

  @override
  String toString() => 'PendingMessage(localId: $localId, failed: $failed)';
}

/// One row of the chat list (chronological).
sealed class ChatEntry {
  const ChatEntry();
}

class StoredEntry extends ChatEntry {
  const StoredEntry(this.message);
  final Message message;
}

class PendingEntry extends ChatEntry {
  const PendingEntry(this.pending);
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

  bool get isEmpty => messages.isEmpty && pending.isEmpty;

  List<ChatEntry> get entries => [
    for (final m in messages) StoredEntry(m),
    for (final p in pending) PendingEntry(p),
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
/// upward) and sending with an optimistic user bubble. Content is never
/// logged. The server stores nothing when the AI fails, so Retry resends the
/// same text without creating a duplicate.
class ChatViewModel extends AsyncNotifier<ChatState> {
  ChatViewModel(this.conversationId);

  final String conversationId;
  int _localIds = 0;

  @override
  Future<ChatState> build() async {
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
  /// too long, or a reply is already pending.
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
    );
    _update((s) => s.copyWith(pending: [...s.pending, pending]));
    await _deliver(pending);
    return true;
  }

  /// Resends a failed message with the same text.
  Future<void> retrySend(String localId) async {
    final current = state.value;
    if (current == null || current.awaitingReply) return;
    final failed = current.pending.where((p) => p.localId == localId);
    if (failed.isEmpty) return;
    final again = PendingMessage(
      localId: localId,
      content: failed.first.content,
    );
    _update(
      (s) => s.copyWith(
        pending: [for (final p in s.pending) p.localId == localId ? again : p],
      ),
    );
    await _deliver(again);
  }

  /// Drops a failed message (it was never stored).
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

  Future<void> _deliver(PendingMessage pending) async {
    try {
      final exchange = await ref
          .read(sendMessageUseCaseProvider)
          .invoke(conversationId, pending.content);
      if (!ref.mounted) return;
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
    } on AppException catch (e) {
      if (!ref.mounted) return;
      if (_isGone(e)) {
        _update((s) => s.copyWith(gone: true));
        return;
      }
      final failed = PendingMessage(
        localId: pending.localId,
        content: pending.content,
        failure: e.message,
      );
      _update(
        (s) => s.copyWith(
          pending: [
            for (final p in s.pending)
              p.localId == pending.localId ? failed : p,
          ],
        ),
      );
    }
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

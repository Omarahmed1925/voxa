import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/validation/conversation_rules.dart';
import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/conversation_page.dart';

/// The state of the next-page request (ui-system.md §4A).
enum LoadMoreStatus {
  idle,
  loading,

  /// The last page request failed: auto-loading pauses until a retry.
  error,
}

/// Home's list: the rows loaded so far, and where pagination stands.
class ConversationsState {
  const ConversationsState({
    required this.items,
    required this.hasNext,
    required this.nextPage,
    this.loadMore = LoadMoreStatus.idle,
    this.creating = false,
  });

  final List<Conversation> items;
  final bool hasNext;

  /// The page [ConversationsViewModel.loadMore] asks for next.
  final int nextPage;
  final LoadMoreStatus loadMore;

  /// A create request is in flight (the "New chat" actions are busy).
  final bool creating;

  /// More than one page was loaded, so an end marker means something.
  bool get pagedThrough => nextPage > 1;

  ConversationsState copyWith({
    List<Conversation>? items,
    bool? hasNext,
    int? nextPage,
    LoadMoreStatus? loadMore,
    bool? creating,
  }) => ConversationsState(
    items: items ?? this.items,
    hasNext: hasNext ?? this.hasNext,
    nextPage: nextPage ?? this.nextPage,
    loadMore: loadMore ?? this.loadMore,
    creating: creating ?? this.creating,
  );
}

/// How a create, rename or delete ended; the screen turns it into a toast or
/// a field error. [message] is safe to show.
sealed class MutationResult {
  const MutationResult();
}

class MutationDone extends MutationResult {
  const MutationDone(this.conversation);

  /// The server's copy (create and rename); `null` for delete.
  final Conversation? conversation;
}

/// Deleted elsewhere (404 `CONVERSATION_NOT_FOUND`): the row is removed.
class MutationGone extends MutationResult {
  const MutationGone();
}

/// The server rejected the input (400): show [message] on the field.
class MutationInvalid extends MutationResult {
  const MutationInvalid(this.message);

  final String message;
}

/// Offline, timeout, server error: the list is back as it was.
class MutationFailed extends MutationResult {
  const MutationFailed(this.message);

  final String message;
}

/// The request was not sent (e.g. a create is already in flight).
class MutationSkipped extends MutationResult {
  const MutationSkipped();
}

/// Loads the conversation list page by page and applies create / rename /
/// delete with optimistic updates and rollback. Titles are never logged.
class ConversationsViewModel extends AsyncNotifier<ConversationsState> {
  /// Bumped on every reload, so a page that arrives after a refresh started
  /// is dropped instead of being appended to the new list.
  int _generation = 0;

  @override
  Future<ConversationsState> build() async {
    ++_generation;
    return _fromFirstPage(await _list(0));
  }

  ConversationsState _fromFirstPage(ConversationPage page) =>
      ConversationsState(
        items: _dedupe(page.items),
        hasNext: page.hasNext,
        nextPage: 1,
      );

  Future<ConversationPage> _list(int page) => ref
      .read(listConversationsUseCaseProvider)
      .invoke(page: page, size: ConversationRules.pageSize);

  /// The full-screen error's Retry: back to the skeleton, then page 0.
  Future<void> retry() async {
    final generation = ++_generation;
    state = const AsyncLoading();
    final result = await AsyncValue.guard(
      () async => _fromFirstPage(await _list(0)),
    );
    if (ref.mounted && generation == _generation) state = result;
  }

  /// Pull-to-refresh: reloads page 0 while the current rows stay visible.
  /// Returns `false` when it failed and the rows were kept.
  Future<bool> refresh() async {
    if (!state.hasValue) {
      await retry();
      return !state.hasError;
    }
    final generation = ++_generation;
    try {
      final page = await _list(0);
      if (!ref.mounted || generation != _generation) return true;
      final creating = state.value?.creating ?? false;
      state = AsyncData(_fromFirstPage(page).copyWith(creating: creating));
      return true;
    } on AppException {
      return false;
    }
  }

  /// Loads the next page. Does nothing while a page is in flight, after a
  /// failed page (until [retryLoadMore]) or at the end.
  Future<void> loadMore() async {
    final current = state.value;
    if (current == null ||
        !current.hasNext ||
        current.loadMore != LoadMoreStatus.idle) {
      return;
    }
    final generation = _generation;
    _update((s) => s.copyWith(loadMore: LoadMoreStatus.loading));
    try {
      final page = await _list(current.nextPage);
      if (!ref.mounted || generation != _generation) return;
      _update((s) {
        // Pages shift under inserts and deletes: never show a row twice.
        final known = {for (final c in s.items) c.id};
        return s.copyWith(
          items: [
            ...s.items,
            for (final c in page.items)
              if (known.add(c.id)) c,
          ],
          hasNext: page.hasNext,
          nextPage: s.nextPage + 1,
          loadMore: LoadMoreStatus.idle,
        );
      });
    } on AppException {
      if (!ref.mounted || generation != _generation) return;
      _update((s) => s.copyWith(loadMore: LoadMoreStatus.error));
    }
  }

  /// The footer's Retry after a failed page.
  Future<void> retryLoadMore() async {
    if (state.value?.loadMore != LoadMoreStatus.error) return;
    _update((s) => s.copyWith(loadMore: LoadMoreStatus.idle));
    await loadMore();
  }

  /// Creates a conversation with the default title and puts it on top. A
  /// second call while one is in flight is skipped.
  Future<MutationResult> create() async {
    final current = state.value;
    if (current == null || current.creating) return const MutationSkipped();
    _update((s) => s.copyWith(creating: true));
    try {
      final created = await ref
          .read(createConversationUseCaseProvider)
          .invoke();
      if (!ref.mounted) return MutationDone(created);
      _update(
        (s) => s.copyWith(
          items: [created, ...s.items.where((c) => c.id != created.id)],
          creating: false,
        ),
      );
      return MutationDone(created);
    } on AppException catch (e) {
      if (ref.mounted) _update((s) => s.copyWith(creating: false));
      return MutationFailed(e.message);
    }
  }

  /// Renames optimistically; the server's answer moves the row to the top
  /// (its `updatedAt` changed). [title] must already be valid.
  Future<MutationResult> rename(String id, String title) async {
    final before = _find(id);
    if (before == null) return const MutationGone();
    final trimmed = title.trim();
    _replace(id, before.copyWith(title: trimmed));
    try {
      final renamed = await ref
          .read(renameConversationUseCaseProvider)
          .invoke(id, trimmed);
      if (ref.mounted) {
        _update(
          (s) =>
              s.copyWith(items: [renamed, ...s.items.where((c) => c.id != id)]),
        );
      }
      return MutationDone(renamed);
    } on AppException catch (e) {
      if (!ref.mounted) return MutationFailed(e.message);
      if (_isGone(e)) {
        _remove(id);
        return const MutationGone();
      }
      _replace(id, before);
      if (e is ServerException && e.statusCode == 400) {
        return MutationInvalid(
          ConversationRules.validateTitle(trimmed) ??
              "This title can't be used",
        );
      }
      return MutationFailed(e.message);
    }
  }

  /// Deletes permanently (the user has confirmed). The row goes at once and
  /// comes back at its place if the request fails.
  Future<MutationResult> delete(String id) async {
    final items = state.value?.items;
    final index = items?.indexWhere((c) => c.id == id) ?? -1;
    if (items == null || index < 0) return const MutationGone();
    final removed = items[index];
    _remove(id);
    try {
      await ref.read(deleteConversationUseCaseProvider).invoke(id);
      return const MutationDone(null);
    } on AppException catch (e) {
      if (_isGone(e)) return const MutationGone();
      if (ref.mounted) {
        _update((s) {
          if (s.items.any((c) => c.id == id)) return s;
          final at = index.clamp(0, s.items.length);
          return s.copyWith(items: [...s.items]..insert(at, removed));
        });
      }
      return MutationFailed(e.message);
    }
  }

  static bool _isGone(AppException e) =>
      e is ServerException && e.code == ApiErrorCodes.conversationNotFound;

  static List<Conversation> _dedupe(List<Conversation> items) {
    final seen = <String>{};
    return [
      for (final c in items)
        if (seen.add(c.id)) c,
    ];
  }

  Conversation? _find(String id) {
    for (final c in state.value?.items ?? const <Conversation>[]) {
      if (c.id == id) return c;
    }
    return null;
  }

  void _replace(String id, Conversation conversation) => _update(
    (s) => s.copyWith(
      items: [for (final c in s.items) c.id == id ? conversation : c],
    ),
  );

  void _remove(String id) => _update(
    (s) => s.copyWith(items: s.items.where((c) => c.id != id).toList()),
  );

  void _update(ConversationsState Function(ConversationsState) change) {
    final current = state.value;
    if (current != null) state = AsyncData(change(current));
  }
}

/// Disposed with Home, so another account never sees this list. No automatic
/// retry: the error state's Retry button is the user's choice.
final conversationsViewModelProvider =
    AsyncNotifierProvider.autoDispose<
      ConversationsViewModel,
      ConversationsState
    >(ConversationsViewModel.new, retry: (_, _) => null);

import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:go_router/go_router.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/validation/conversation_rules.dart';
import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/presentation/home/conversation_dates.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/conversations_view_model.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_dialog.dart';
import 'package:voxa/widgets/app_list_row.dart';
import 'package:voxa/widgets/app_toast.dart';
import 'package:voxa/widgets/paginated_list_footer.dart';
import 'package:voxa/widgets/state_view.dart';

/// Home: the signed-in user's conversations (DESIGN_SYSTEM.md §8). One list,
/// one "New chat" action, rows with rename and delete, page-by-page loading.
///
/// Tapping a row, or creating a chat, opens the Assistant (`/chat/:id`);
/// the list refreshes on return (title and order may have changed).
class HomeScreen extends ConsumerStatefulWidget {
  const HomeScreen({super.key});

  static const String title = 'Conversations';
  static const String newChat = 'New chat';
  static const String emptyTitle = 'Your conversations will appear here';
  static const String emptyMessage = 'Start a chat and it stays here.';
  static const String errorTitle = 'Unable to load conversations';
  static const String errorMessage = 'Check your connection and try again.';
  static const String endLabel = 'No more conversations';
  static const String loadingLabel = 'Loading conversations';
  static const String renameLabel = 'Rename';
  static const String deleteLabel = 'Delete';
  static const String moreOptions = 'More options';
  static const String accountTooltip = 'Account';
  static const String logOut = 'Log out';
  static const String galleryTooltip = 'Gallery';

  @override
  ConsumerState<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends ConsumerState<HomeScreen> {
  final ScrollController _scroll = ScrollController();
  final GlobalKey<RefreshIndicatorState> _refreshKey = GlobalKey();
  bool _fabExtended = true;

  /// Upward drag within the current drag; see [AppSizes.fabRevealScroll].
  double _revealScroll = 0;

  ConversationsViewModel get _vm =>
      ref.read(conversationsViewModelProvider.notifier);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() => _prefetch();

  /// The FAB shrinks to its icon while the user drags down the list, and
  /// shows its label again after a deliberate drag back up (one drag of at
  /// least [AppSizes.fabRevealScroll]), or at the top. Only the user's own
  /// drags count: flings, the jitter as a finger lifts, and the list changing
  /// size under the user do not.
  bool _onScrollNotification(ScrollNotification notification) {
    if (notification.depth != 0) return false;
    if (notification is ScrollStartNotification) {
      _revealScroll = 0;
      return false;
    }
    if (notification is! ScrollUpdateNotification) return false;
    final update = notification;
    final delta = update.scrollDelta ?? 0;
    var extended = _fabExtended;
    if (update.metrics.pixels <= 0) {
      extended = true;
    } else if (update.dragDetails != null && delta > 0) {
      _revealScroll = 0;
      extended = false;
    } else if (update.dragDetails != null && delta < 0) {
      _revealScroll -= delta;
      if (_revealScroll >= AppSizes.fabRevealScroll) extended = true;
    }
    if (extended != _fabExtended) setState(() => _fabExtended = extended);
    return false;
  }

  /// Asks for the next page while about one screen of rows is left; also
  /// when the rows do not fill the screen yet.
  void _prefetch() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    if (position.extentAfter < position.viewportDimension) {
      unawaited(_vm.loadMore());
    }
  }

  Future<void> _create() async {
    final result = await _vm.create();
    if (!mounted) return;
    switch (result) {
      case MutationDone(:final conversation):
        _scrollToTop();
        if (conversation != null) await _open(conversation);
      case MutationFailed(:final message):
        AppToast.error(
          context,
          "Couldn't create a chat. $message",
          action: ToastAction(StateView.retryLabel, _create),
        );
      case MutationGone() || MutationInvalid() || MutationSkipped():
        break;
    }
  }

  void _scrollToTop() {
    if (!_scroll.hasClients) return;
    final motion = AppMotion.of(context);
    final duration = AppMotion.resolve(context, motion.medium);
    if (duration == Duration.zero) {
      _scroll.jumpTo(0);
    } else {
      unawaited(
        _scroll.animateTo(0, duration: duration, curve: motion.standard),
      );
    }
  }

  Future<void> _refresh() async {
    final ok = await _vm.refresh();
    if (!ok && mounted) {
      AppToast.error(
        context,
        "Couldn't refresh conversations",
        action: ToastAction(
          StateView.retryLabel,
          () => unawaited(_refreshKey.currentState?.show()),
        ),
      );
    }
  }

  /// Opens the Assistant; on return the list reloads (the chat may have set
  /// the title and moved the conversation to the top).
  Future<void> _open(Conversation conversation) async {
    await context.push(AppRoutes.chatPath(conversation.id));
    if (mounted) unawaited(_vm.refresh());
  }

  Future<void> _openGallery() async {
    await context.push(AppRoutes.gallery);
    // "Start a chat" there may have added a chat; titles may have changed.
    if (mounted) unawaited(_vm.refresh());
  }

  Future<void> _rename(Conversation conversation) async {
    MutationResult? outcome;
    String? submitted;
    await AppDialog.input(
      context,
      title: 'Rename conversation',
      label: 'Title',
      confirmLabel: HomeScreen.renameLabel,
      initialValue: conversation.title,
      validator: ConversationRules.validateTitle,
      onSubmit: (value) async {
        if (value.trim() == conversation.title) return null;
        final result = await _vm.rename(conversation.id, value);
        // A server rejection stays on the field; the dialog stays open.
        if (result is MutationInvalid) return result.message;
        outcome = result;
        submitted = value;
        return null;
      },
    );
    if (!mounted) return;
    _announceRename(conversation, outcome, submitted);
  }

  void _announceRename(
    Conversation conversation,
    MutationResult? outcome,
    String? title,
  ) {
    switch (outcome) {
      case MutationDone():
        AppToast.success(context, 'Conversation renamed');
      case MutationGone():
        AppToast.info(context, 'That conversation was already deleted');
      case MutationFailed(:final message):
        AppToast.error(
          context,
          "Couldn't rename the conversation. $message",
          // Polite: the dialog has closed; do not interrupt (003 carry-forward).
          polite: true,
          action: ToastAction(StateView.retryLabel, () async {
            final retried = await _vm.rename(conversation.id, title!);
            if (mounted) _announceRename(conversation, retried, title);
          }),
        );
      case MutationInvalid(:final message):
        AppToast.error(context, message);
      case MutationSkipped() || null:
        break;
    }
  }

  /// Permanent delete always asks first; Cancel is the safe default.
  Future<bool> _confirmDelete() => AppDialog.destructive(
    context,
    title: 'Delete conversation?',
    message: 'This permanently deletes the conversation and its messages.',
    confirmLabel: HomeScreen.deleteLabel,
  );

  Future<void> _deleteWithConfirmation(Conversation conversation) async {
    if (await _confirmDelete() && mounted) await _delete(conversation);
  }

  Future<void> _delete(Conversation conversation) async {
    final result = await _vm.delete(conversation.id);
    if (!mounted) return;
    switch (result) {
      case MutationDone():
        AppToast.success(context, 'Conversation deleted');
      case MutationGone():
        AppToast.info(context, 'That conversation was already deleted');
      case MutationFailed(:final message):
        AppToast.error(
          context,
          "Couldn't delete the conversation. $message",
          action: ToastAction(
            StateView.retryLabel,
            () => unawaited(_delete(conversation)),
          ),
        );
      case MutationInvalid() || MutationSkipped():
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(conversationsViewModelProvider);
    final list = state.value;
    final hasRows = list != null && list.items.isNotEmpty;
    // A new page can leave the screen still not full: keep loading.
    if (hasRows && list.hasNext && list.loadMore == LoadMoreStatus.idle) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) _prefetch();
      });
    }

    // On wide windows the bar lines up with the centered list below it.
    final inset = _ReadableWidth.insetOf(context);
    return Scaffold(
      appBar: AppBar(
        title: const Text(HomeScreen.title),
        titleSpacing: NavigationToolbar.kMiddleSpacing + inset,
        actions: [
          // Always shown: existing images stay viewable with the flag off,
          // and an empty Gallery explains the feature (spec 007 AC26).
          IconButton(
            tooltip: HomeScreen.galleryTooltip,
            icon: const Icon(Icons.photo_library_outlined),
            onPressed: () => unawaited(_openGallery()),
          ),
          const _AccountMenu(),
          SizedBox(width: AppSpacing.xs + inset),
        ],
      ),
      // Hidden while the list is empty: the empty state's "New chat" is
      // then the one action (owner's decision, 2026-12-06).
      // On wide windows the FAB keeps to the centered column's right edge,
      // the same inset as the bar, instead of the window corner.
      floatingActionButton: hasRows
          ? Padding(
              padding: EdgeInsetsDirectional.only(end: inset),
              child: _NewChatFab(
                extended: _fabExtended,
                busy: list.creating,
                onPressed: _create,
              ),
            )
          : null,
      body: _ReadableWidth(
        child: AsyncStateSwitcher<ConversationsState>(
          value: state,
          isEmpty: (s) => s.items.isEmpty,
          loading: (_) => const SingleChildScrollView(
            physics: NeverScrollableScrollPhysics(),
            child: AppListRowSkeleton(
              count: AppSizes.listSkeletonRows,
              semanticsLabel: HomeScreen.loadingLabel,
            ),
          ),
          empty: (_) => StateView.empty(
            icon: Icons.graphic_eq_outlined,
            title: HomeScreen.emptyTitle,
            message: HomeScreen.emptyMessage,
            actionLabel: HomeScreen.newChat,
            actionIcon: Icons.add,
            actionVariant: AppButtonVariant.primary,
            actionLoading: list?.creating ?? false,
            onAction: _create,
          ),
          error: (_, _) => StateView.error(
            title: HomeScreen.errorTitle,
            message: HomeScreen.errorMessage,
            onAction: () => unawaited(_vm.retry()),
          ),
          data: (_, data) => RefreshIndicator(
            key: _refreshKey,
            onRefresh: _refresh,
            child: NotificationListener<ScrollNotification>(
              onNotification: _onScrollNotification,
              child: _ConversationList(
                state: data,
                controller: _scroll,
                now: ref.watch(clockProvider)(),
                onOpen: (c) => unawaited(_open(c)),
                onRename: _rename,
                onDelete: _deleteWithConfirmation,
                confirmSwipeDelete: _confirmDelete,
                onSwipeDeleted: _delete,
                onRetryLoadMore: () => unawaited(_vm.retryLoadMore()),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Centers the content at a readable width on medium and expanded windows;
/// full width on phones. Rows never stretch edge to edge on a tablet.
class _ReadableWidth extends StatelessWidget {
  const _ReadableWidth({required this.child});

  final Widget child;

  /// Space on each side of the centered content; 0 on compact windows.
  static double insetOf(BuildContext context) => math.max(
    0,
    (MediaQuery.sizeOf(context).width - AppSizes.contentMaxWidth) / 2,
  );

  @override
  Widget build(BuildContext context) => Align(
    alignment: Alignment.topCenter,
    child: ConstrainedBox(
      constraints: const BoxConstraints(maxWidth: AppSizes.contentMaxWidth),
      child: child,
    ),
  );
}

/// One entry of the flat list: a recency header or a row.
sealed class _Entry {
  const _Entry();
}

class _HeaderEntry extends _Entry {
  const _HeaderEntry(this.section);

  final RecencySection section;
}

class _RowEntry extends _Entry {
  const _RowEntry(this.conversation);

  final Conversation conversation;
}

class _ConversationList extends StatelessWidget {
  const _ConversationList({
    required this.state,
    required this.controller,
    required this.now,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
    required this.confirmSwipeDelete,
    required this.onSwipeDeleted,
    required this.onRetryLoadMore,
  });

  final ConversationsState state;
  final ScrollController controller;
  final DateTime now;
  final ValueChanged<Conversation> onOpen;
  final ValueChanged<Conversation> onRename;
  final ValueChanged<Conversation> onDelete;
  final Future<bool> Function() confirmSwipeDelete;
  final ValueChanged<Conversation> onSwipeDeleted;
  final VoidCallback onRetryLoadMore;

  List<_Entry> _entries() {
    final entries = <_Entry>[];
    RecencySection? current;
    for (final conversation in state.items) {
      final section = RecencySection.of(conversation.updatedAt, now);
      if (section != current) {
        entries.add(_HeaderEntry(section));
        current = section;
      }
      entries.add(_RowEntry(conversation));
    }
    return entries;
  }

  FooterStatus get _footer => switch (state.loadMore) {
    LoadMoreStatus.loading => FooterStatus.loading,
    LoadMoreStatus.error => FooterStatus.error,
    LoadMoreStatus.idle => state.hasNext ? FooterStatus.idle : FooterStatus.end,
  };

  @override
  Widget build(BuildContext context) {
    final entries = _entries();
    return ListView.builder(
      controller: controller,
      // Pull-to-refresh works even when the rows do not fill the screen.
      physics: const AlwaysScrollableScrollPhysics(),
      // Room for the FAB, which grows with the text scale, plus the system
      // inset, so the last row is never covered (003 carry-forward).
      padding: EdgeInsets.only(
        bottom:
            MediaQuery.textScalerOf(context).scale(AppSizes.fabClearance) +
            MediaQuery.paddingOf(context).bottom,
      ),
      itemCount: entries.length + 1,
      itemBuilder: (context, index) {
        if (index == entries.length) {
          return PaginatedListFooter(
            status: _footer,
            onRetry: onRetryLoadMore,
            loadingLabel: 'Loading more conversations',
            errorMessage: "Couldn't load more conversations",
            // A quiet marker only after paging through; never under a
            // short list.
            endLabel: state.pagedThrough ? HomeScreen.endLabel : null,
          );
        }
        return switch (entries[index]) {
          _HeaderEntry(:final section) => AppSectionHeader(
            section.label,
            key: ValueKey('header-${section.name}'),
          ),
          _RowEntry(:final conversation) => _ConversationRow(
            key: ValueKey(conversation.id),
            conversation: conversation,
            meta: conversationMeta(context, conversation.updatedAt, now),
            onOpen: () => onOpen(conversation),
            onRename: () => onRename(conversation),
            onDelete: () => onDelete(conversation),
            confirmSwipeDelete: confirmSwipeDelete,
            onSwipeDeleted: () => onSwipeDeleted(conversation),
          ),
        };
      },
    );
  }
}

enum _RowAction { rename, delete }

class _ConversationRow extends StatelessWidget {
  const _ConversationRow({
    super.key,
    required this.conversation,
    required this.meta,
    required this.onOpen,
    required this.onRename,
    required this.onDelete,
    required this.confirmSwipeDelete,
    required this.onSwipeDeleted,
  });

  final Conversation conversation;
  final String meta;
  final VoidCallback onOpen;
  final VoidCallback onRename;
  final VoidCallback onDelete;
  final Future<bool> Function() confirmSwipeDelete;
  final VoidCallback onSwipeDeleted;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Dismissible(
      key: ValueKey('swipe-${conversation.id}'),
      direction: DismissDirection.endToStart,
      // The swipe only opens the confirmation; Cancel puts the row back.
      confirmDismiss: (_) => confirmSwipeDelete(),
      onDismissed: (_) => onSwipeDeleted(),
      background: ColoredBox(
        color: scheme.errorContainer,
        child: Align(
          alignment: AlignmentDirectional.centerEnd,
          child: Padding(
            padding: const EdgeInsetsDirectional.only(end: AppSpacing.xl),
            child: Icon(
              Icons.delete_outline,
              color: scheme.onErrorContainer,
              size: AppSizes.iconMd,
            ),
          ),
        ),
      ),
      child: AppListRow(
        title: conversation.title,
        meta: meta,
        onTap: onOpen,
        onLongPress: onRename,
        semanticActions: {
          const CustomSemanticsAction(label: HomeScreen.renameLabel): onRename,
          const CustomSemanticsAction(label: HomeScreen.deleteLabel): onDelete,
        },
        trailing: PopupMenuButton<_RowAction>(
          tooltip: HomeScreen.moreOptions,
          icon: const Icon(Icons.more_vert_outlined),
          onSelected: (action) => switch (action) {
            _RowAction.rename => onRename(),
            _RowAction.delete => onDelete(),
          },
          itemBuilder: (context) => [
            const PopupMenuItem(
              value: _RowAction.rename,
              child: _MenuLabel(
                icon: Icons.edit_outlined,
                label: HomeScreen.renameLabel,
              ),
            ),
            PopupMenuItem(
              value: _RowAction.delete,
              child: _MenuLabel(
                icon: Icons.delete_outline,
                label: HomeScreen.deleteLabel,
                color: scheme.error,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MenuLabel extends StatelessWidget {
  const _MenuLabel({required this.icon, required this.label, this.color});

  final IconData icon;
  final String label;
  final Color? color;

  @override
  Widget build(BuildContext context) => Row(
    mainAxisSize: MainAxisSize.min,
    children: [
      Icon(icon, size: AppSizes.iconSm, color: color),
      const SizedBox(width: AppSpacing.md),
      Flexible(
        child: Text(
          label,
          style: color == null
              ? null
              : DefaultTextStyle.of(context).style.copyWith(color: color),
        ),
      ),
    ],
  );
}

class _NewChatFab extends StatelessWidget {
  const _NewChatFab({
    required this.extended,
    required this.busy,
    required this.onPressed,
  });

  final bool extended;
  final bool busy;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    final icon = busy
        ? const InlineSpinner()
        : Icon(Icons.add, size: scaledIconSize(context, AppSizes.iconMd));
    return MergeSemantics(
      child: Semantics(
        value: busy ? AppButton.loadingValue : null,
        child: FloatingActionButton.extended(
          // Ignores taps while a create is in flight.
          onPressed: busy ? null : onPressed,
          isExtended: extended,
          tooltip: extended ? null : HomeScreen.newChat,
          icon: icon,
          label: const Text(HomeScreen.newChat),
        ),
      ),
    );
  }
}

enum _AccountAction { logOut }

/// The account menu: who is signed in, and Log out.
class _AccountMenu extends ConsumerWidget {
  const _AccountMenu();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final auth = ref.watch(authStateProvider);
    final theme = Theme.of(context);
    final user = auth is Authenticated ? auth.user : null;
    return PopupMenuButton<_AccountAction>(
      tooltip: HomeScreen.accountTooltip,
      icon: const Icon(Icons.account_circle_outlined),
      onSelected: (_) {
        AppToast.dismissAll();
        // The router moves to Login once the auth state changes.
        unawaited(ref.read(authStateProvider.notifier).logout());
      },
      itemBuilder: (context) => [
        if (user != null)
          PopupMenuItem<_AccountAction>(
            enabled: false,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(user.displayName, style: theme.textTheme.titleSmall),
                Text(
                  user.email,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
                  ),
                ),
              ],
            ),
          ),
        const PopupMenuItem(
          value: _AccountAction.logOut,
          child: _MenuLabel(
            icon: Icons.logout_outlined,
            label: HomeScreen.logOut,
          ),
        ),
      ],
    );
  }
}

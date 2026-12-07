import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/validation/message_rules.dart';
import 'package:voxa/presentation/providers/chat_view_model.dart';
import 'package:voxa/presentation/providers/tts_preference_view_model.dart';
import 'package:voxa/presentation/providers/voice_view_model.dart';
import 'package:voxa/presentation/screens/voice/voice_controls.dart';
import 'package:voxa/widgets/app_dialog.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/app_skeleton.dart';
import 'package:voxa/widgets/app_toast.dart';
import 'package:voxa/widgets/state_view.dart';

/// The Assistant: one conversation, text and voice chat (DESIGN_SYSTEM.md).
/// Newest at the bottom (reversed list), older pages load when scrolling up.
/// A failed message stays on screen with Retry until the screen closes; it is
/// not stored anywhere. Voice: the composer's slot is the mic while the text
/// field is empty (Send once there is text); the final transcript is sent
/// like typed text, and replies are read aloud when the app bar switch is on.
class AssistantScreen extends ConsumerStatefulWidget {
  const AssistantScreen({super.key, required this.conversationId});

  final String conversationId;

  static const String title = 'Assistant';
  static const String inputHint = 'Message Voxa';
  static const String sendLabel = 'Send';
  static const String thinkingLabel = 'Assistant is thinking';
  static const String emptyTitle = 'Ask me anything';
  static const String emptyMessage =
      'Type a message below, or try one of these.';
  static const String olderError = "Couldn't load earlier messages";
  static const String loadingHistory = 'Loading messages';
  static const String loadingOlder = 'Loading earlier messages';
  static const String jumpToLatest = 'Jump to latest';
  static const String discardLabel = 'Discard';
  static const List<String> examplePrompts = [
    'Plan a relaxing weekend for me',
    'Explain how rainbows form',
    'Help me write a short thank-you note',
  ];

  @override
  ConsumerState<AssistantScreen> createState() => _AssistantScreenState();
}

class _AssistantScreenState extends ConsumerState<AssistantScreen> {
  final _input = TextEditingController();
  final _focus = FocusNode();
  final _scroll = ScrollController();
  late final AppLifecycleListener _lifecycle;
  bool _showJump = false;

  ChatViewModel get _vm =>
      ref.read(chatViewModelProvider(widget.conversationId).notifier);

  VoiceViewModel get _voice =>
      ref.read(voiceViewModelProvider(widget.conversationId).notifier);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    _input.addListener(() => setState(() {}));
    // Background: stop speaking and cancel listening (no audio off-screen).
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) => _voice.onLifecycleChanged(state),
    );
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    _input.dispose();
    _focus.dispose();
    _scroll.dispose();
    super.dispose();
  }

  void _onScroll() {
    if (!_scroll.hasClients) return;
    final position = _scroll.position;
    // Reversed list: extentAfter is the distance to the oldest loaded message.
    if (position.extentAfter < position.viewportDimension / 2) {
      unawaited(_vm.loadOlder());
    }
    final show = position.pixels > AppSizes.jumpToLatestThreshold;
    if (show != _showJump) setState(() => _showJump = show);
  }

  void _jumpToLatest() {
    if (!_scroll.hasClients) return;
    final duration = AppMotion.resolve(context, AppMotion.of(context).medium);
    if (duration == Duration.zero) {
      _scroll.jumpTo(0);
    } else {
      unawaited(
        _scroll.animateTo(0, duration: duration, curve: Curves.easeOutCubic),
      );
    }
  }

  Future<void> _send() async {
    final text = _input.text;
    if (!MessageRules.canSend(text)) return;
    final sent = _vm.send(text);
    _input.clear();
    _jumpToLatest();
    await sent;
  }

  void _onMic() {
    FocusScope.of(context).unfocus();
    unawaited(_voice.onMicTap());
  }

  void _announce(String message) => unawaited(
    SemanticsService.sendAnnouncement(
      View.of(context),
      message,
      Directionality.of(context),
    ),
  );

  void _toggleReadAloud() {
    final enabled = !readRepliesAloud(ref);
    toggleReadRepliesAloud(ref);
    _announce(
      enabled ? VoiceCopy.readAloudEnabled : VoiceCopy.readAloudDisabled,
    );
  }

  Future<void> _showRationale() async {
    final accepted = await AppDialog.confirm(
      context,
      title: VoiceCopy.rationaleTitle,
      message: VoiceCopy.rationaleMessage,
      confirmLabel: VoiceCopy.rationaleContinue,
      dismissLabel: VoiceCopy.rationaleNotNow,
    );
    if (!mounted) return;
    unawaited(_voice.onRationaleResult(accepted: accepted));
  }

  void _onVoiceChange(VoiceState? previous, VoiceState next) {
    if (next.phase == VoicePhase.rationale &&
        previous?.phase != VoicePhase.rationale) {
      unawaited(_showRationale());
    }
    if (next.phase == VoicePhase.listening &&
        previous?.phase != VoicePhase.listening) {
      _jumpToLatest();
    }
    if (next.phase == VoicePhase.sending &&
        previous?.phase != VoicePhase.sending) {
      // The final words, announced once (the partials are not).
      _announce('${VoiceCopy.youSaid}: ${next.transcript}');
      _jumpToLatest();
    }
    final draft = next.draft;
    if (draft != null && next.draftSeq != previous?.draftSeq) {
      _input.text = draft;
      _input.selection = TextSelection.collapsed(offset: draft.length);
      _focus.requestFocus();
    }
    final notice = next.notice;
    if (notice != null && next.noticeSeq != previous?.noticeSeq) {
      _showNotice(notice);
    }
  }

  void _showNotice(VoiceNotice notice) {
    switch (notice) {
      case VoiceNotice.noSpeech:
        AppToast.info(context, VoiceCopy.noSpeech);
      case VoiceNotice.networkRequired:
        AppToast.warning(context, VoiceCopy.networkRequired);
      case VoiceNotice.unavailable:
        AppToast.info(context, VoiceCopy.unavailable);
      case VoiceNotice.failed:
        AppToast.error(context, VoiceCopy.failed, polite: true);
      case VoiceNotice.permissionDenied:
        AppToast.info(context, VoiceCopy.permissionDenied);
      case VoiceNotice.permanentlyDenied:
        AppToast.info(
          context,
          VoiceCopy.permanentlyDenied,
          action: ToastAction(
            VoiceCopy.openSettings,
            () => unawaited(_voice.openSettings()),
          ),
        );
      case VoiceNotice.tooLong:
        AppToast.warning(context, VoiceCopy.tooLong);
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = chatViewModelProvider(widget.conversationId);
    ref.listen(provider, (previous, next) {
      if (next.value?.gone == true && previous?.value?.gone != true) {
        AppToast.info(context, 'This conversation no longer exists.');
        if (context.canPop()) context.pop();
      }
    });
    final voiceProvider = voiceViewModelProvider(widget.conversationId);
    ref.listen(voiceProvider, _onVoiceChange);
    final chat = ref.watch(provider);
    // Only what the screen shows: partial transcripts must not rebuild the
    // message list or the composer (the status panel watches those alone).
    final (phase, unavailable) = ref.watch(
      voiceProvider.select((v) => (v.phase, v.unavailable)),
    );
    final readAloud = readRepliesAloud(ref);
    final awaiting = chat.value?.awaitingReply ?? false;
    final canSend =
        chat.hasValue && !awaiting && MessageRules.canSend(_input.text);
    // Voice owns the slot while it is busy; otherwise Send once there is text.
    final voiceActive = switch (phase) {
      VoicePhase.listening ||
      VoicePhase.finalizing ||
      VoicePhase.rationale ||
      VoicePhase.requestingPermission => true,
      _ => false,
    };
    final showSend = !voiceActive && _input.text.trim().isNotEmpty;
    final micMode = micModeFor(
      phase,
      unavailable: unavailable,
      awaitingReply: awaiting || !chat.hasValue,
    );

    return Scaffold(
      resizeToAvoidBottomInset: true,
      appBar: AppBar(
        title: const Text(AssistantScreen.title),
        actions: [
          ReadAloudToggle(enabled: readAloud, onPressed: _toggleReadAloud),
          const SizedBox(width: AppSpacing.xs),
        ],
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSizes.chatMaxWidth),
            child: LayoutBuilder(
              builder: (context, constraints) => Column(
                children: [
                  Expanded(
                    child: GestureDetector(
                      behavior: HitTestBehavior.translucent,
                      onTap: () => FocusScope.of(context).unfocus(),
                      child: Stack(
                        children: [
                          Positioned.fill(child: _body(chat)),
                          if (_showJump)
                            PositionedDirectional(
                              end: AppSpacing.lg,
                              bottom: AppSpacing.lg,
                              child: FloatingActionButton.small(
                                heroTag: null,
                                tooltip: AssistantScreen.jumpToLatest,
                                onPressed: _jumpToLatest,
                                child: const Icon(Icons.arrow_downward),
                              ),
                            ),
                        ],
                      ),
                    ),
                  ),
                  // The live transcript is read here only.
                  Consumer(
                    builder: (context, ref, _) => VoiceStatusPanel(
                      voice: ref.watch(voiceProvider),
                      maxHeight:
                          constraints.maxHeight *
                          AppSizes.voicePanelMaxHeightFactor,
                      onStopSpeaking: () => unawaited(_voice.stopSpeaking()),
                    ),
                  ),
                  _Composer(
                    controller: _input,
                    focusNode: _focus,
                    canSend: canSend,
                    onSend: _send,
                    showSend: showSend,
                    micMode: micMode,
                    onMic: _onMic,
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _body(AsyncValue<ChatState> chat) {
    if (chat.hasError && !chat.hasValue) {
      return StateView.error(
        title: "Couldn't load messages",
        message: 'Check your connection and try again.',
        onAction: () => unawaited(_vm.retry()),
      );
    }
    final state = chat.value;
    if (state == null) return const _HistorySkeleton();
    if (state.isEmpty) {
      return _EmptyChat(
        onPrompt: (prompt) {
          _input.text = prompt;
          _input.selection = TextSelection.collapsed(offset: prompt.length);
          _focus.requestFocus();
        },
      );
    }
    final entries = state.entries;
    final showThinking = state.awaitingReply;
    final showTop = state.hasMore || state.loadOlder == LoadMoreStatus.error;
    final count = entries.length + (showThinking ? 1 : 0) + (showTop ? 1 : 0);
    return ListView.builder(
      controller: _scroll,
      reverse: true,
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.lg,
        vertical: AppSpacing.md,
      ),
      itemCount: count,
      itemBuilder: (context, index) {
        var i = index;
        if (showThinking) {
          if (i == 0) return const _ThinkingIndicator();
          i--;
        }
        if (i < entries.length) {
          final entry = entries[entries.length - 1 - i];
          return switch (entry) {
            StoredEntry(:final message) => _Bubble(
              key: ValueKey(message.id),
              isUser: message.isUser,
              text: message.content,
            ),
            PendingEntry(:final pending) => _PendingBubble(
              key: ValueKey(pending.localId),
              pending: pending,
              retryEnabled: !state.awaitingReply,
              onRetry: () => unawaited(_vm.retrySend(pending.localId)),
              onDiscard: () => _vm.discard(pending.localId),
            ),
          };
        }
        return state.loadOlder == LoadMoreStatus.error
            ? _OlderError(onRetry: () => unawaited(_vm.retryLoadOlder()))
            : const _OlderSkeleton();
      },
    );
  }
}

class _Bubble extends StatelessWidget {
  const _Bubble({super.key, required this.isUser, required this.text});

  final bool isUser;
  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final style = Theme.of(context).textTheme.bodyLarge
        ?.copyWith(color: isUser ? scheme.onPrimary : scheme.onSurface);
    const radius = Radius.circular(AppRadius.lg);
    const tail = Radius.circular(AppRadius.sm);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Align(
        alignment: isUser
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: LayoutBuilder(
          builder: (context, constraints) => ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: constraints.maxWidth * AppSizes.bubbleMaxWidthFactor,
            ),
            child: Semantics(
              label: '${isUser ? 'You said' : 'Assistant said'} $text',
              excludeSemantics: true,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  color: isUser ? scheme.primary : scheme.surfaceContainerHigh,
                  borderRadius: BorderRadiusDirectional.only(
                    topStart: radius,
                    topEnd: radius,
                    bottomStart: isUser ? radius : tail,
                    bottomEnd: isUser ? tail : radius,
                  ),
                ),
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: AppSpacing.lg,
                    vertical: AppSpacing.md,
                  ),
                  child: SelectableText(text, style: style),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _PendingBubble extends StatelessWidget {
  const _PendingBubble({
    super.key,
    required this.pending,
    required this.retryEnabled,
    required this.onRetry,
    required this.onDiscard,
  });

  final PendingMessage pending;
  final bool retryEnabled;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;

  @override
  Widget build(BuildContext context) {
    final failure = pending.failure;
    final bubble = _Bubble(isUser: true, text: pending.content);
    if (failure == null) return bubble;
    final theme = Theme.of(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Full contrast: the error row below marks the failure, not a fade.
        bubble,
        Semantics(
          liveRegion: true,
          container: true,
          label: 'Not sent. $failure',
          child: ExcludeSemantics(
            child: Padding(
              padding: const EdgeInsets.only(top: AppSpacing.xs),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                // The icon sits on the first line when the text wraps.
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    Icons.error_outline,
                    size: scaledIconSize(context, AppSizes.iconSm),
                    color: theme.colorScheme.error,
                  ),
                  const SizedBox(width: AppSpacing.xs),
                  Flexible(
                    child: Text(
                      failure,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.error,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
        Wrap(
          alignment: WrapAlignment.end,
          spacing: AppSpacing.sm,
          children: [
            TextButton(
              onPressed: onDiscard,
              child: const Text(AssistantScreen.discardLabel),
            ),
            TextButton.icon(
              onPressed: retryEnabled ? onRetry : null,
              icon: Icon(
                Icons.refresh_outlined,
                size: scaledIconSize(context, AppSizes.iconSm),
              ),
              label: const Text(StateView.retryLabel),
            ),
          ],
        ),
      ],
    );
  }
}

class _ThinkingIndicator extends StatefulWidget {
  const _ThinkingIndicator();

  @override
  State<_ThinkingIndicator> createState() => _ThinkingIndicatorState();
}

class _ThinkingIndicatorState extends State<_ThinkingIndicator>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.tokens.skeletonCycle,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (AppMotion.reduced(context)) {
      _controller.stop();
    } else if (!_controller.isAnimating) {
      unawaited(_controller.repeat());
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final reduced = AppMotion.reduced(context);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Align(
        alignment: AlignmentDirectional.centerStart,
        child: Semantics(
          liveRegion: true,
          label: AssistantScreen.thinkingLabel,
          child: ExcludeSemantics(
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: scheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
              child: Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: AppSpacing.lg,
                  vertical: AppSpacing.lg,
                ),
                child: AnimatedBuilder(
                  animation: _controller,
                  builder: (context, _) => Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      for (var i = 0; i < 3; i++) ...[
                        if (i > 0) const SizedBox(width: AppSpacing.xs),
                        _dot(scheme, reduced ? 1 : _opacity(i)),
                      ],
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  double _opacity(int i) {
    final phase = (_controller.value * 3 - i) % 3;
    return phase < 1 ? 1 : 0.4;
  }

  Widget _dot(ColorScheme scheme, double opacity) => Opacity(
    opacity: opacity,
    child: Container(
      width: AppSizes.thinkingDot,
      height: AppSizes.thinkingDot,
      decoration: BoxDecoration(
        color: scheme.onSurfaceVariant,
        shape: BoxShape.circle,
      ),
    ),
  );
}

class _HistorySkeleton extends StatelessWidget {
  const _HistorySkeleton();

  @override
  Widget build(BuildContext context) => AppSkeleton(
    semanticsLabel: AssistantScreen.loadingHistory,
    child: ListView(
      reverse: true,
      physics: const NeverScrollableScrollPhysics(),
      padding: const EdgeInsets.all(AppSpacing.lg),
      children: const [
        _SkeletonBubble(isUser: false, widthFactor: 0.75, lines: 3),
        _SkeletonBubble(isUser: true, widthFactor: 0.5, lines: 1),
        _SkeletonBubble(isUser: false, widthFactor: 0.8, lines: 2),
        _SkeletonBubble(isUser: true, widthFactor: 0.6, lines: 2),
        _SkeletonBubble(isUser: false, widthFactor: 0.55, lines: 1),
      ],
    ),
  );
}

class _OlderSkeleton extends StatelessWidget {
  const _OlderSkeleton();

  @override
  Widget build(BuildContext context) => const AppSkeleton(
    semanticsLabel: AssistantScreen.loadingOlder,
    child: _SkeletonBubble(isUser: false, widthFactor: 0.7, lines: 2),
  );
}

/// A bubble-shaped bone (the shared skeleton ignores containers, so a real
/// `_Bubble` would show only text bars). Height follows the text scale.
class _SkeletonBubble extends StatelessWidget {
  const _SkeletonBubble({
    required this.isUser,
    required this.widthFactor,
    required this.lines,
  });

  final bool isUser;
  final double widthFactor;
  final int lines;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge;
    final lineHeight = MediaQuery.textScalerOf(context)
        .scale((style?.fontSize ?? 16) * (style?.height ?? 1.5));
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Align(
        alignment: isUser
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: FractionallySizedBox(
          widthFactor: widthFactor,
          child: Skeleton.leaf(
            child: Container(
              height: lines * lineHeight + 2 * AppSpacing.md,
              decoration: BoxDecoration(
                color: theme.colorScheme.surfaceContainerHigh,
                borderRadius: BorderRadius.circular(AppRadius.lg),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _OlderError extends StatelessWidget {
  const _OlderError({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: AppSpacing.sm),
        child: Wrap(
          alignment: WrapAlignment.center,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: AppSpacing.sm,
          children: [
            Text(
              AssistantScreen.olderError,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
            TextButton(
              onPressed: onRetry,
              child: const Text(StateView.retryLabel),
            ),
          ],
        ),
      ),
    );
  }
}

class _EmptyChat extends StatelessWidget {
  const _EmptyChat({required this.onPrompt});

  final ValueChanged<String> onPrompt;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, constraints) => SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.screen),
        child: ConstrainedBox(
          // Centered in the free space when it fits; scrolls at large text.
          constraints: BoxConstraints(
            minHeight: constraints.maxHeight - 2 * AppSpacing.screen,
          ),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.chat_bubble_outline,
                size: AppSizes.stateIcon,
                color: theme.colorScheme.primary,
              ),
              const SizedBox(height: AppSpacing.lg),
              Text(
                AssistantScreen.emptyTitle,
                style: theme.textTheme.titleLarge,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.sm),
              Text(
                AssistantScreen.emptyMessage,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: AppSpacing.xl),
              // Equal-width prompts: one column, full width, 48dp+ targets.
              for (final prompt in AssistantScreen.examplePrompts)
                Padding(
                  padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                  child: SizedBox(
                    width: double.infinity,
                    child: OutlinedButton(
                      style: OutlinedButton.styleFrom(
                        minimumSize: const Size.fromHeight(
                          AppSizes.minTouchTarget,
                        ),
                        // Room around wrapped text at large sizes.
                        padding: const EdgeInsets.symmetric(
                          horizontal: AppSpacing.lg,
                          vertical: AppSpacing.md,
                        ),
                      ),
                      onPressed: () => onPrompt(prompt),
                      child: Text(prompt, textAlign: TextAlign.center),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _Composer extends StatelessWidget {
  const _Composer({
    required this.controller,
    required this.focusNode,
    required this.canSend,
    required this.onSend,
    required this.showSend,
    required this.micMode,
    required this.onMic,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final bool canSend;
  final VoidCallback onSend;

  /// The shared slot shows Send (text present) or the mic.
  final bool showSend;
  final MicMode micMode;
  final VoidCallback onMic;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return DecoratedBox(
      decoration: BoxDecoration(
        color: scheme.surface,
        border: Border(top: BorderSide(color: scheme.outlineVariant)),
      ),
      child: Padding(
        // Same inset on both sides as the bubbles (16dp).
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.sm,
          AppSpacing.lg,
          AppSpacing.sm,
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.end,
          children: [
            Expanded(
              child: TextField(
                controller: controller,
                focusNode: focusNode,
                minLines: 1,
                maxLines: 5,
                keyboardType: TextInputType.multiline,
                textInputAction: TextInputAction.newline,
                textCapitalization: TextCapitalization.sentences,
                maxLength: MessageRules.maxLength,
                // A spoken message over the limit lands here for editing:
                // never cut it silently, let the user shorten it.
                maxLengthEnforcement:
                    controller.text.runes.length > MessageRules.maxLength
                    ? MaxLengthEnforcement.none
                    : MaxLengthEnforcement.enforced,
                buildCounter:
                    (
                      context, {
                      required currentLength,
                      required isFocused,
                      required maxLength,
                    }) => currentLength < MessageRules.counterThreshold
                    ? null
                    : Text(
                        '$currentLength / $maxLength',
                        semanticsLabel:
                            '$currentLength of $maxLength characters',
                      ),
                decoration: const InputDecoration(
                  hintText: AssistantScreen.inputHint,
                ),
              ),
            ),
            const SizedBox(width: AppSpacing.sm),
            AnimatedSwitcher(
              duration: AppMotion.resolve(context, AppMotion.of(context).short),
              child: showSend
                  ? IconButton.filled(
                      key: const ValueKey('send'),
                      onPressed: canSend ? onSend : null,
                      tooltip: AssistantScreen.sendLabel,
                      style: IconButton.styleFrom(
                        fixedSize: const Size.square(AppSizes.composerAction),
                        minimumSize: const Size.square(AppSizes.composerAction),
                      ),
                      icon: const Icon(Icons.arrow_upward),
                    )
                  : MicButton(
                      key: const ValueKey('mic'),
                      mode: micMode,
                      onPressed: onMic,
                    ),
            ),
          ],
        ),
      ),
    );
  }
}

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:skeletonizer/skeletonizer.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_radius.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/core/theme/status_colors.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/validation/message_rules.dart';
import 'package:voxa/domain/models/content_report.dart';
import 'package:voxa/domain/models/message.dart';
import 'package:voxa/presentation/images/image_bubble.dart';
import 'package:voxa/presentation/report/report_button.dart';
import 'package:voxa/presentation/report/report_sheet.dart';
import 'package:voxa/presentation/report/reported_notice.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';
import 'package:voxa/presentation/providers/chat_view_model.dart';
import 'package:voxa/presentation/providers/feature_flags_view_model.dart';
import 'package:voxa/presentation/providers/talk_view_model.dart';
import 'package:voxa/presentation/providers/tts_preference_view_model.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/presentation/providers/usage_view_model.dart';
import 'package:voxa/presentation/usage/reset_time.dart';
import 'package:voxa/presentation/providers/voice_view_model.dart';
import 'package:voxa/presentation/screens/talk/talk_action.dart';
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

  /// With image generation on (spec 007 AC22): says images are possible.
  /// Short, and allowed two lines, so the image cue survives 200% text.
  static const String inputHintImages = 'Ask or describe an image';

  /// The extra empty-chat suggestion shown only with image generation on.
  static const String imagePrompt = 'Draw a lighthouse at dusk';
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
  static const String replyingLabel = 'Assistant is replying';
  static const String repliedAnnouncement = 'Assistant replied';
  static const String interruptedLabel = 'Reply interrupted, not saved.';
  static const String notSentLabel = 'Not sent.';
  static const String sendPendingHint = 'Wait for the reply to finish';
  static String retryIn(int seconds) => 'Try again in $seconds s';

  // Daily limits (spec 008 AC17): calm notes, not errors.
  static const String limitReached = 'Daily limit reached.';
  static String chatLimitNote(String at, String hint) =>
      '$limitReached Replies start again at $at, $hint.';
  static String imageLimitNote(String at, String hint) =>
      'Daily image limit reached. Images start again at $at, $hint. '
      'You can still chat.';
  // When the banner above the composer already gives the reset time and
  // what still works, the turn shows no note of its own (one message, not
  // two; 008 UI review).
  static String chatUsedUp(String at) =>
      'Replies are used up for today. Images still work. Resets at $at.';
  static String imagesUsedUp(String at) =>
      'Images are used up for today. Chat still works. Resets at $at.';
  static String allUsedUp(String at) => '$limitReached Resets at $at.';
  static String retryInSemantics(int seconds) =>
      'Retry available in $seconds seconds';

  /// Debug-only build counters for the rebuild-scope tests (spec 006 AC21):
  /// a keystroke rebuilds only the composer, a delta only the live bubble.
  @visibleForTesting
  static int debugScreenBuilds = 0;
  @visibleForTesting
  static int debugComposerBuilds = 0;
  @visibleForTesting
  static int debugReplyBuilds = 0;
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

  /// Reported replies the user chose to show again (this screen only).
  final Set<String> _revealed = {};

  ChatViewModel get _vm =>
      ref.read(chatViewModelProvider(widget.conversationId).notifier);

  VoiceViewModel get _voice =>
      ref.read(voiceViewModelProvider(widget.conversationId).notifier);

  @override
  void initState() {
    super.initState();
    _scroll.addListener(_onScroll);
    // No listener on _input here: the composer listens to it itself, so a
    // keystroke never rebuilds the screen or the message list.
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

  /// Opens Talk over this chat (spec 011). Voice here stops first; "Type
  /// instead" comes back with the composer focused.
  Future<void> _openTalk() async {
    FocusScope.of(context).unfocus();
    _voice.yieldToTalk();
    final result = await context.push<TalkExit>(
      AppRoutes.talkPath(widget.conversationId),
    );
    if (!mounted) return;
    switch (result) {
      case TalkExit.typeInstead:
        _focus.requestFocus();
      case TalkExit.gone:
        AppToast.info(context, 'This conversation no longer exists.');
        if (context.canPop()) context.pop();
        return;
      case _:
        break;
    }
    _jumpToLatest();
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
    assert(() {
      AssistantScreen.debugScreenBuilds++;
      return true;
    }());
    ref.listen(provider, (previous, next) {
      // Under Talk, Talk closes first and reports it (no double pop).
      final onTop = ModalRoute.of(context)?.isCurrent ?? true;
      if (!onTop) return;
      if (next.value?.gone == true && previous?.value?.gone != true) {
        AppToast.info(context, 'This conversation no longer exists.');
        if (context.canPop()) context.pop();
      }
      if (_replyCompleted(previous?.value, next.value)) {
        // Once per turn, after done: the deltas themselves are silent.
        _announce(AssistantScreen.repliedAnnouncement);
      }
    });
    // Spec 010: the server asked for AI consent again (403 AI_CONSENT_REQUIRED
    // on a send): this chat is replaced by the consent screen, which reopens
    // it after "Agree". The router's redirect covers opening a chat.
    ref.listen(authStateProvider, (previous, next) {
      final hadConsent = previous is Authenticated && previous.user.aiConsent;
      if (hadConsent && next is Authenticated && !next.user.aiConsent) {
        context.pushReplacement(
          AppRoutes.aiConsentPath(
            next: AppRoutes.chatPath(widget.conversationId),
          ),
        );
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
    // Talk needs a loaded chat and a speech engine (spec 011 AC13).
    final talkOffered =
        chat.hasValue &&
        (ref.watch(speechEngineAvailableProvider).value ?? false);
    // Voice owns the slot while it is busy; otherwise Send once there is text.
    final voiceActive = switch (phase) {
      VoicePhase.listening ||
      VoicePhase.finalizing ||
      VoicePhase.rationale ||
      VoicePhase.requestingPermission => true,
      _ => false,
    };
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
          if (talkOffered) ...[
            TalkAction(onPressed: () => unawaited(_openTalk())),
            // Two separate 48dp targets, never touching.
            const SizedBox(width: AppSpacing.xs),
          ],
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
                  const _LimitBanner(),
                  _Composer(
                    imagesEnabled: ref.watch(imageGenerationEnabledProvider),
                    controller: _input,
                    focusNode: _focus,
                    busy: !chat.hasValue || awaiting,
                    voiceActive: voiceActive,
                    onSend: _send,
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

  /// The report sheet for an assistant message; hidden once it is reported.
  Future<void> _report(Message message) async {
    final reported = await reportContent(
      context,
      ReportedMessage(message.id, isImage: message.isImage),
    );
    if (reported && mounted) _vm.markReported(message.id);
  }

  /// A turn ended with both messages stored (not on failure or discard).
  static bool _replyCompleted(ChatState? before, ChatState? after) {
    if (before == null || after == null || !before.awaitingReply) return false;
    if (after.awaitingReply || after.messages.isEmpty) return false;
    final last = after.messages.last;
    return !last.isUser && !before.messages.any((m) => m.id == last.id);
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
        imagesEnabled: ref.watch(imageGenerationEnabledProvider),
        onPrompt: (prompt) {
          _input.text = prompt;
          _input.selection = TextSelection.collapsed(offset: prompt.length);
          _focus.requestFocus();
        },
      );
    }
    final entries = state.entries;
    // Before the first text only; then the live bubble takes its place. An
    // image turn shows its own placeholder instead.
    final creatingImage = state.creatingImage;
    final showThinking =
        state.awaitingReply && !state.streaming && !creatingImage;
    final showTop = state.hasMore || state.loadOlder == LoadMoreStatus.error;
    final count =
        entries.length +
        (showThinking || creatingImage ? 1 : 0) +
        (showTop ? 1 : 0);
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
        if (showThinking || creatingImage) {
          if (i == 0) {
            return creatingImage
                ? const ImagePendingBubble()
                : const _ThinkingIndicator();
          }
          i--;
        }
        if (i < entries.length) {
          final entry = entries[entries.length - 1 - i];
          return switch (entry) {
            StoredEntry(:final message)
                when message.reported && !_revealed.contains(message.id) =>
              ReportedNotice(
                key: ValueKey('hidden-${message.id}'),
                isImage: message.isImage,
                onShow: () => setState(() => _revealed.add(message.id)),
              ),
            StoredEntry(:final message) when message.isImage => ImageBubble(
              key: ValueKey(message.id),
              messageId: message.id,
              path: message.imageUrl!,
              prompt: message.content,
              onReport: message.reported
                  ? null
                  : () => unawaited(_report(message)),
            ),
            StoredEntry(:final message) => _Bubble(
              key: ValueKey(message.id),
              isUser: message.isUser,
              text: message.content,
              onReport: message.isUser || message.reported
                  ? null
                  : () => unawaited(_report(message)),
            ),
            PendingEntry(:final pending) => _PendingBubble(
              key: ValueKey(pending.localId),
              pending: pending,
              retryEnabled: !state.awaitingReply,
              onRetry: () => unawaited(_vm.retrySend(pending.localId)),
              onDiscard: () => _vm.discard(pending.localId),
            ),
            ReplyEntry(:final pending) when pending.streaming =>
              _StreamingBubble(
                key: ValueKey('reply-${pending.localId}'),
                text: _vm.replyText,
              ),
            ReplyEntry(:final pending) => _InterruptedReply(
              key: ValueKey('reply-${pending.localId}'),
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

/// The shape and color of a chat bubble; the caller supplies the text.
class _BubbleFrame extends StatelessWidget {
  const _BubbleFrame({
    required this.isUser,
    required this.child,
    this.trailing,
  });

  final bool isUser;
  final Widget child;

  /// Beside the bubble's bottom end (the report button of a reply).
  final Widget? trailing;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    const radius = Radius.circular(AppRadius.lg);
    const tail = Radius.circular(AppRadius.sm);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: AppSpacing.xs),
      child: Align(
        alignment: isUser
            ? AlignmentDirectional.centerEnd
            : AlignmentDirectional.centerStart,
        child: LayoutBuilder(
          builder: (context, constraints) => _withTrailing(
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: trailing == null
                    ? constraints.maxWidth * AppSizes.bubbleMaxWidthFactor
                    // Room for the 48dp button beside it at any width.
                    : (constraints.maxWidth * AppSizes.bubbleMaxWidthFactor)
                          .clamp(
                            0,
                            constraints.maxWidth - AppSizes.minTouchTarget,
                          )
                          .toDouble(),
              ),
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
                  child: child,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _withTrailing(Widget bubble) {
    final trailing = this.trailing;
    if (trailing == null) return bubble;
    return Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Flexible(child: bubble),
        trailing,
      ],
    );
  }
}

TextStyle? _bubbleStyle(BuildContext context, {required bool isUser}) {
  final scheme = Theme.of(context).colorScheme;
  return Theme.of(context).textTheme.bodyLarge
      ?.copyWith(color: isUser ? scheme.onPrimary : scheme.onSurface);
}

class _Bubble extends StatelessWidget {
  const _Bubble({
    super.key,
    required this.isUser,
    required this.text,
    this.onReport,
  });

  final bool isUser;
  final String text;

  /// An assistant reply's report button (spec 010); `null` shows none.
  final VoidCallback? onReport;

  @override
  Widget build(BuildContext context) {
    final onReport = this.onReport;
    return _BubbleFrame(
      isUser: isUser,
      trailing: onReport == null
          ? null
          : ReportButton(isImage: false, onPressed: onReport),
      child: Semantics(
        label: '${isUser ? 'You said' : 'Assistant said'} $text',
        excludeSemantics: true,
        child: SelectableText(
          text,
          style: _bubbleStyle(context, isUser: isUser),
        ),
      ),
    );
  }
}

/// The reply while it streams. Only this widget listens to the text, behind a
/// RepaintBoundary, so a delta repaints the bubble and nothing else. For
/// screen readers it is one steady "Assistant is replying" (no live region:
/// no per-token announcements); the screen announces once at the end.
class _StreamingBubble extends StatelessWidget {
  const _StreamingBubble({super.key, required this.text});

  final ValueListenable<String> text;

  @override
  Widget build(BuildContext context) {
    final reduced = AppMotion.reduced(context);
    final style = _bubbleStyle(context, isUser: false);
    return RepaintBoundary(
      child: Semantics(
        container: true,
        label: AssistantScreen.replyingLabel,
        excludeSemantics: true,
        child: _BubbleFrame(
          isUser: false,
          child: ValueListenableBuilder<String>(
            valueListenable: text,
            builder: (context, value, _) {
              assert(() {
                AssistantScreen.debugReplyBuilds++;
                return true;
              }());
              // Reduced motion: the text simply updates, no caret.
              if (reduced) return Text(value, style: style);
              return Text.rich(
                TextSpan(
                  // The word joiner keeps the caret on the line of the last
                  // word: the line never breaks just before the caret.
                  text: '$value\u2060',
                  children: [
                    WidgetSpan(
                      alignment: PlaceholderAlignment.middle,
                      child: _Caret(style: style),
                    ),
                  ],
                ),
                style: style,
              );
            },
          ),
        ),
      ),
    );
  }
}

/// A thin primary caret after the newest word, fading in and out (motion on
/// only). It marks the reply as still arriving.
class _Caret extends StatefulWidget {
  const _Caret({required this.style});

  final TextStyle? style;

  @override
  State<_Caret> createState() => _CaretState();
}

class _CaretState extends State<_Caret> with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: AppMotion.tokens.long,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _controller.duration = AppMotion.of(context).long;
    if (!_controller.isAnimating) {
      unawaited(_controller.repeat(reverse: true));
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = MediaQuery.textScalerOf(context)
        .scale(widget.style?.fontSize ?? AppSizes.iconSm);
    return Padding(
      padding: const EdgeInsetsDirectional.only(start: AppSpacing.xs),
      child: FadeTransition(
        opacity: CurvedAnimation(
          parent: _controller,
          curve: AppMotion.of(context).standard,
        ),
        child: SizedBox(
          width: AppSizes.streamCaretWidth,
          height: fontSize,
          child: ColoredBox(color: Theme.of(context).colorScheme.primary),
        ),
      ),
    );
  }
}

/// Icon plus text (never color alone), announced once when it appears.
class _FailureNote extends StatelessWidget {
  const _FailureNote({required this.text, required this.alignEnd});

  final String text;
  final bool alignEnd;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Semantics(
      liveRegion: true,
      container: true,
      label: text,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: alignEnd
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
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
                  text,
                  // bodyMedium (009 carry-forward): a failure is read, not a
                  // caption.
                  style: theme.textTheme.bodyMedium?.copyWith(
                    color: theme.colorScheme.error,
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

/// A daily limit stopped this turn: a calm info note (icon and text, never
/// color alone) with the local reset time. Announced once when it appears.
class _LimitNote extends ConsumerWidget {
  const _LimitNote({
    required this.resetsAt,
    required this.image,
    required this.alignEnd,
  });

  final DateTime resetsAt;
  final bool image;
  final bool alignEnd;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final theme = Theme.of(context);
    final now = ref.read(clockProvider)();
    final at = resetClock(context, resetsAt);
    final hint = resetHint(resetsAt, now);
    final bannerKind = _limitBannerKind(ref.watch(usageProvider).value);
    final bannerHasTime =
        bannerKind != null && (image ? bannerKind.image : bannerKind.chat);
    if (bannerHasTime) return const SizedBox.shrink();
    final text = image
        ? AssistantScreen.imageLimitNote(at, hint)
        : AssistantScreen.chatLimitNote(at, hint);
    return Semantics(
      liveRegion: true,
      container: true,
      label: text,
      child: ExcludeSemantics(
        child: Padding(
          padding: const EdgeInsets.only(top: AppSpacing.xs),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            mainAxisAlignment: alignEnd
                ? MainAxisAlignment.end
                : MainAxisAlignment.start,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Icon(
                Icons.schedule_outlined,
                size: scaledIconSize(context, AppSizes.iconSm),
                color: StatusColors.of(context).info.color,
              ),
              const SizedBox(width: AppSpacing.xs),
              Flexible(
                child: Text(
                  text,
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: theme.colorScheme.onSurfaceVariant,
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

/// Which used-up kinds the banner covers (with the reset time), or `null`
/// when it is hidden.
({bool chat, bool image})? _limitBannerKind(Usage? usage) {
  if (usage == null || usage.resetsAt == null) return null;
  final chatFull = usage.chatFull;
  final imageFull = usage.imageGenerationEnabled && usage.imageFull;
  if (!chatFull && !imageFull) return null;
  return (chat: chatFull, image: imageFull);
}

/// Above the composer while a daily limit is used up (from the usage
/// counts): what still works and when the rest resets. Nothing otherwise.
class _LimitBanner extends ConsumerWidget {
  const _LimitBanner();

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final usage = ref.watch(usageProvider).value;
    final kind = _limitBannerKind(usage);
    if (usage == null || kind == null) return const SizedBox.shrink();
    final resetsAt = usage.resetsAt!;
    final imagesOn = usage.imageGenerationEnabled;
    final chatFull = kind.chat;
    final imageFull = kind.image;
    final at = resetClock(context, resetsAt);
    final text = chatFull && imagesOn && !imageFull
        ? AssistantScreen.chatUsedUp(at)
        : chatFull
        ? AssistantScreen.allUsedUp(at)
        : AssistantScreen.imagesUsedUp(at);
    final theme = Theme.of(context);
    final tone = StatusColors.of(context).info;
    return Semantics(
      container: true,
      liveRegion: true,
      label: text,
      child: ExcludeSemantics(
        child: ColoredBox(
          color: tone.container,
          child: Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: AppSpacing.sm,
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(
                  Icons.schedule_outlined,
                  size: scaledIconSize(context, AppSizes.iconSm),
                  color: tone.onContainer,
                ),
                const SizedBox(width: AppSpacing.sm),
                Expanded(
                  child: Text(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: tone.onContainer,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Discard and Retry of a failed turn (48dp targets from the theme). On AI
/// busy with a server hint (or a short limit), Retry stays disabled and
/// counts down first; on a daily limit only Discard shows until the reset,
/// then Retry.
class _TurnActions extends StatefulWidget {
  const _TurnActions({
    super.key,
    required this.retryEnabled,
    required this.retryAfterSeconds,
    required this.onRetry,
    required this.onDiscard,
    required this.alignEnd,
    this.availableAt,
  });

  final bool retryEnabled;
  final int? retryAfterSeconds;

  /// A daily limit: Retry is disabled until this moment (UTC).
  final DateTime? availableAt;
  final VoidCallback onRetry;
  final VoidCallback onDiscard;
  final bool alignEnd;

  @override
  State<_TurnActions> createState() => _TurnActionsState();
}

class _TurnActionsState extends State<_TurnActions> {
  static const Duration _tick = Duration(seconds: 1);
  Timer? _timer;
  Timer? _resetTimer;
  int _wait = 0;
  bool _beforeReset = false;

  @override
  void initState() {
    super.initState();
    _arm();
  }

  /// A new 429 for the same turn (another Retry-After or reset time) starts
  /// the wait again (009 carry-forward).
  @override
  void didUpdateWidget(_TurnActions oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.retryAfterSeconds != widget.retryAfterSeconds ||
        oldWidget.availableAt != widget.availableAt) {
      _timer?.cancel();
      _resetTimer?.cancel();
      _wait = 0;
      _beforeReset = false;
      _arm();
    }
  }

  void _arm() {
    final availableAt = widget.availableAt;
    if (availableAt != null) {
      final left = availableAt.difference(DateTime.now());
      if (left > Duration.zero) {
        _beforeReset = true;
        _resetTimer = Timer(left, () {
          if (mounted) setState(() => _beforeReset = false);
        });
      }
      return;
    }
    _wait = widget.retryAfterSeconds ?? 0;
    if (_wait > 0) {
      _timer = Timer.periodic(_tick, (timer) {
        setState(() => _wait--);
        if (_wait <= 0) timer.cancel();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _resetTimer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_beforeReset && widget.availableAt != null) {
      // The note (or the banner) gives the reset time; Retry appears then.
      return Wrap(
        alignment: widget.alignEnd ? WrapAlignment.end : WrapAlignment.start,
        children: [
          TextButton(
            onPressed: widget.onDiscard,
            child: const Text(AssistantScreen.discardLabel),
          ),
        ],
      );
    }
    final waiting = _wait > 0;
    return Wrap(
      alignment: widget.alignEnd ? WrapAlignment.end : WrapAlignment.start,
      spacing: AppSpacing.sm,
      children: [
        TextButton(
          onPressed: widget.onDiscard,
          child: const Text(AssistantScreen.discardLabel),
        ),
        Semantics(
          label: waiting ? AssistantScreen.retryInSemantics(_wait) : null,
          excludeSemantics: waiting,
          child: TextButton.icon(
            // The countdown is information the user needs: its disabled text
            // uses muted ink (>= 4.5:1, app_palette_contrast_test), not the
            // 38% disabled ink (006 carry-forward).
            style: TextButton.styleFrom(
              disabledForegroundColor: Theme.of(context)
                  .colorScheme
                  .onSurfaceVariant,
              disabledIconColor: Theme.of(context).colorScheme.onSurfaceVariant,
            ),
            onPressed: widget.retryEnabled && !waiting ? widget.onRetry : null,
            icon: Icon(
              waiting ? Icons.schedule_outlined : Icons.refresh_outlined,
              size: scaledIconSize(context, AppSizes.iconSm),
            ),
            label: Text(
              waiting ? AssistantScreen.retryIn(_wait) : StateView.retryLabel,
            ),
          ),
        ),
      ],
    );
  }
}

/// The user's side of an unsent turn. Failed before any reply text: the
/// "Not sent" note and the actions sit under it.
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
    // Streaming, or failed mid-stream (the reply below carries the note).
    if (failure == null || pending.partialReply != null) return bubble;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        // Full contrast: the error row below marks the failure, not a fade.
        bubble,
        if (pending.limitResetsAt case final resetsAt?)
          _LimitNote(
            resetsAt: resetsAt,
            image: pending.imageLimit,
            alignEnd: true,
          )
        else
          _FailureNote(
            text: '${AssistantScreen.notSentLabel} $failure',
            alignEnd: true,
          ),
        _TurnActions(
          key: ObjectKey(pending),
          retryEnabled: retryEnabled,
          retryAfterSeconds: pending.retryAfterSeconds,
          availableAt: pending.limitResetsAt,
          onRetry: onRetry,
          onDiscard: onDiscard,
          alignEnd: true,
        ),
      ],
    );
  }
}

/// A reply that broke mid-stream: the text that arrived stays readable,
/// marked as interrupted and not saved, with Retry (a fresh turn) and Discard.
class _InterruptedReply extends StatelessWidget {
  const _InterruptedReply({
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
    final partial = pending.partialReply ?? '';
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Semantics(
          label: 'Assistant said, incomplete: $partial',
          excludeSemantics: true,
          child: _BubbleFrame(
            isUser: false,
            child: SelectableText(
              partial,
              style: _bubbleStyle(context, isUser: false),
            ),
          ),
        ),
        _FailureNote(
          text: '${AssistantScreen.interruptedLabel} ${pending.failure ?? ''}',
          alignEnd: false,
        ),
        _TurnActions(
          key: ObjectKey(pending),
          retryEnabled: retryEnabled,
          retryAfterSeconds: pending.retryAfterSeconds,
          onRetry: onRetry,
          onDiscard: onDiscard,
          alignEnd: false,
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
  const _EmptyChat({required this.imagesEnabled, required this.onPrompt});

  /// Adds the image suggestion; never shown with image generation off.
  final bool imagesEnabled;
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
              for (final prompt in [
                ...AssistantScreen.examplePrompts,
                if (imagesEnabled) AssistantScreen.imagePrompt,
              ])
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

/// Listens to the text field itself, so a keystroke rebuilds only this.
class _Composer extends StatelessWidget {
  const _Composer({
    required this.imagesEnabled,
    required this.controller,
    required this.focusNode,
    required this.busy,
    required this.voiceActive,
    required this.onSend,
    required this.micMode,
    required this.onMic,
  });

  /// The hint mentions images only when image generation is on.
  final bool imagesEnabled;
  final TextEditingController controller;
  final FocusNode focusNode;

  /// History loading or a reply pending: Send is disabled with a hint.
  final bool busy;

  /// Voice owns the action slot (listening, permission flow).
  final bool voiceActive;
  final VoidCallback onSend;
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
        child: ValueListenableBuilder<TextEditingValue>(
          valueListenable: controller,
          builder: (context, value, _) {
            assert(() {
              AssistantScreen.debugComposerBuilds++;
              return true;
            }());
            final text = value.text;
            final canSend = !busy && MessageRules.canSend(text);
            // The shared slot shows Send (text present) or the mic.
            final showSend = !voiceActive && text.trim().isNotEmpty;
            return Row(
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
                        text.runes.length > MessageRules.maxLength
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
                    decoration: InputDecoration(
                      hintText: imagesEnabled
                          ? AssistantScreen.inputHintImages
                          : AssistantScreen.inputHint,
                      // Two lines at most: at large text the image cue wraps
                      // instead of being cut; the field grows as typed.
                      hintMaxLines: 2,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                AnimatedSwitcher(
                  duration: AppMotion.resolve(
                    context,
                    AppMotion.of(context).short,
                  ),
                  child: showSend
                      ? IconButton.filled(
                          key: const ValueKey('send'),
                          onPressed: canSend ? onSend : null,
                          // Disabled while a reply arrives: say why.
                          tooltip: busy
                              ? AssistantScreen.sendPendingHint
                              : AssistantScreen.sendLabel,
                          style: IconButton.styleFrom(
                            fixedSize: const Size.square(
                              AppSizes.composerAction,
                            ),
                            minimumSize: const Size.square(
                              AppSizes.composerAction,
                            ),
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
            );
          },
        ),
      ),
    );
  }
}

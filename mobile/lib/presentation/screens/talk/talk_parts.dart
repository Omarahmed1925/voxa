import 'dart:async';

import 'package:flutter/foundation.dart' show ValueListenable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/presentation/providers/talk_view_model.dart';
import 'package:voxa/presentation/screens/assistant_screen.dart';
import 'package:voxa/presentation/screens/talk/talk_copy.dart';
import 'package:voxa/presentation/screens/voice/voice_controls.dart';
import 'package:voxa/presentation/usage/reset_time.dart';
import 'package:voxa/widgets/app_button.dart';
import 'package:voxa/widgets/state_view.dart';

/// Debug-only build counters for the rebuild-scope test (spec 011 AC16):
/// a partial transcript rebuilds only the words, a delta only the reply.
@visibleForTesting
abstract final class TalkDebug {
  static int controlBuilds = 0;
  static int transcriptBuilds = 0;
  static int replyBuilds = 0;

  static void reset() {
    controlBuilds = 0;
    transcriptBuilds = 0;
    replyBuilds = 0;
  }
}

/// The loop: the exchange (scrolls), the status line, and Stop. A tap
/// anywhere while Voxa thinks or speaks interrupts it.
class TalkLoopView extends StatelessWidget {
  const TalkLoopView({
    super.key,
    required this.conversationId,
    required this.phase,
    required this.onInterrupt,
    required this.onStop,
  });

  final String conversationId;
  final TalkPhase phase;
  final VoidCallback onInterrupt;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    assert(() {
      TalkDebug.controlBuilds++;
      return true;
    }());
    final interruptible = phase.interruptible;
    return Semantics(
      onTap: interruptible ? onInterrupt : null,
      onTapHint: interruptible ? TalkCopy.interruptHint : null,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        excludeFromSemantics: true,
        onTap: interruptible ? onInterrupt : null,
        // One readable column, centered like the notices and Stop.
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSizes.formMaxWidth),
            child: SizedBox.expand(child: _column()),
          ),
        ),
      ),
    );
  }

  Widget _column() => Column(
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.md,
          AppSpacing.lg,
          // A clear edge where the scrolled reply fades out.
          AppSpacing.md,
        ),
        child: TalkStatusLine(conversationId: conversationId, phase: phase),
      ),
      Expanded(
        child: TalkExchange(conversationId: conversationId, phase: phase),
      ),
      Padding(
        padding: const EdgeInsets.only(
          top: AppSpacing.md,
          bottom: AppSpacing.xl,
        ),
        child: TalkStopControl(
          listening: phase == TalkPhase.listening,
          onStop: onStop,
        ),
      ),
    ],
  );
}

/// The phase as icon and text ("Listening", "Speak when you're ready"),
/// and "N turns left today" when few are left. Rebuilt on a phase change
/// only (the count is its own small listener).
class TalkStatusLine extends StatelessWidget {
  const TalkStatusLine({
    super.key,
    required this.conversationId,
    required this.phase,
  });

  final String conversationId;
  final TalkPhase phase;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final scheme = theme.colorScheme;
    final active = phase == TalkPhase.listening || phase == TalkPhase.speaking;
    // The screen announces each phase once; this text is read in place.
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        ExcludeSemantics(
          child: Icon(
            TalkCopy.phaseIcon(phase),
            size: scaledIconSize(context, AppSizes.iconMd),
            color: active ? scheme.primary : scheme.onSurfaceVariant,
          ),
        ),
        const SizedBox(width: AppSpacing.md),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                TalkCopy.phaseLabel(phase),
                style: theme.textTheme.titleMedium?.copyWith(
                  color: scheme.onSurface,
                ),
              ),
              Text(
                TalkCopy.phaseHint(phase),
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: scheme.onSurfaceVariant,
                ),
              ),
              _TurnsLeft(conversationId: conversationId),
            ],
          ),
        ),
      ],
    );
  }
}

class _TurnsLeft extends ConsumerWidget {
  const _TurnsLeft({required this.conversationId});

  final String conversationId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final left = ref.watch(
      talkViewModelProvider(conversationId)
          .select((s) => s.lowOnTurns ? s.turnsLeft : null),
    );
    if (left == null) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final tone = theme.colorScheme.onSurfaceVariant;
    return Padding(
      padding: const EdgeInsets.only(top: AppSpacing.xs),
      child: Row(
        children: [
          Icon(
            Icons.schedule_outlined,
            size: scaledIconSize(context, AppSizes.iconSm),
            color: tone,
          ),
          const SizedBox(width: AppSpacing.xs),
          Flexible(
            child: Text(
              TalkCopy.turnsLeft(left),
              style: theme.textTheme.labelLarge?.copyWith(color: tone),
            ),
          ),
        ],
      ),
    );
  }
}

/// What was said and what Voxa answers, newest at the bottom. While
/// listening the last reply stays above the live words (muted); while
/// thinking or speaking the question comes first and the reply fills in
/// under it. Empty: one serif line (the empty state).
class TalkExchange extends ConsumerWidget {
  const TalkExchange({
    super.key,
    required this.conversationId,
    required this.phase,
  });

  final String conversationId;
  final TalkPhase phase;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = talkViewModelProvider(conversationId);
    final vm = ref.read(provider.notifier);
    final reply = vm.reply;
    final answering =
        phase == TalkPhase.thinking || phase == TalkPhase.speaking;
    // Emptiness changes rarely: the words themselves are read below.
    final hasWords = ref.watch(
      provider.select((s) => s.transcript.trim().isNotEmpty),
    );
    return ValueListenableBuilder<bool>(
      valueListenable: vm.hasReply,
      builder: (context, hasReply, _) {
        if (!hasWords && !hasReply) {
          return _EmptyExchange(
            text: phase == TalkPhase.listening
                ? TalkCopy.emptyPrompt
                : TalkCopy.emptyChecking,
          );
        }
        return LayoutBuilder(
          builder: (context, constraints) => _layout(
            context,
            constraints.maxHeight,
            hasWords: hasWords,
            hasReply: hasReply,
            answering: answering,
            reply: reply,
          ),
        );
      },
    );
  }

  /// Both turns when there is room (the question capped to a share of the
  /// height, the reply in the rest, each label pinned above its words);
  /// on short screens or large text only the newest turn; and when even
  /// that does not fit, the newest turn scrolls whole under the fade.
  Widget _layout(
    BuildContext context,
    double height, {
    required bool hasWords,
    required bool hasReply,
    required bool answering,
    required ValueListenable<String> reply,
  }) {
    final theme = Theme.of(context);
    final scaler = MediaQuery.textScalerOf(context);
    final label = theme.textTheme.labelLarge!;
    final body = theme.textTheme.bodyLarge!;
    final labelHeight =
        scaler.scale(label.fontSize!) * (label.height ?? 1) + AppSpacing.xs;
    final lineHeight = scaler.scale(body.fontSize!) * (body.height ?? 1);
    final room = height - AppSpacing.md;
    const gap = AppSpacing.lg;
    // The question in 2.5 lines and the reply in 2 at least; less reads
    // as fragments, so only the newest turn shows.
    final bothNeed = 2 * labelHeight + 4.5 * lineHeight + gap;
    final replyIsNewest = answering ? hasReply : !hasWords;

    Widget column(List<Widget> children) => Padding(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.md,
      ),
      child: Column(
        // Close to Stop; the words grow upwards.
        mainAxisAlignment: MainAxisAlignment.end,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    );

    if (hasWords && hasReply && room >= bothNeed) {
      final you = _YouBlock(
        conversationId: conversationId,
        maxHeight: (room * AppSizes.voicePanelMaxHeightFactor).clamp(
          // 3 lines of room show 2.5 (see _YouBlock).
          3 * lineHeight,
          room - bothNeed + 3 * lineHeight,
        ),
      );
      final answer = Flexible(
        child: _ReplyBlock(reply: reply, current: answering),
      );
      const space = SizedBox(height: gap);
      return column(answering ? [you, space, answer] : [answer, space, you]);
    }
    if (room >= labelHeight + lineHeight) {
      return column([
        if (replyIsNewest)
          Flexible(
            child: _ReplyBlock(reply: reply, current: answering),
          )
        else
          _YouBlock(
            conversationId: conversationId,
            maxHeight: room - labelHeight,
          ),
      ]);
    }
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
      child: TalkFadingScroll(
        child: replyIsNewest
            ? _ReplyBlock(reply: reply, current: answering, bounded: false)
            : _YouBlock(
                conversationId: conversationId,
                maxHeight: double.infinity,
              ),
      ),
    );
  }
}

class _EmptyExchange extends StatelessWidget {
  const _EmptyExchange({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(AppSpacing.xl),
        child: Text(
          text,
          textAlign: TextAlign.center,
          style: theme.textTheme.headlineSmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _Label extends StatelessWidget {
  const _Label(this.text);

  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.xs),
      child: Text(
        text,
        style: theme.textTheme.labelLarge?.copyWith(
          color: theme.colorScheme.onSurfaceVariant,
        ),
      ),
    );
  }
}

/// The user's words: live while listening (at most 4 lines, then it
/// scrolls, DESIGN_SYSTEM.md §4), the sent words after.
class _YouBlock extends ConsumerWidget {
  const _YouBlock({required this.conversationId, required this.maxHeight});

  final String conversationId;
  final double maxHeight;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    assert(() {
      TalkDebug.transcriptBuilds++;
      return true;
    }());
    final transcript = ref.watch(
      talkViewModelProvider(conversationId).select((s) => s.transcript),
    );
    if (transcript.trim().isEmpty) return const SizedBox.shrink();
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge!.copyWith(
      color: theme.colorScheme.onSurface,
    );
    final line =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) * style.height!;
    final lines = line * AppSizes.transcriptMaxLines;
    // Squeezed below 4 lines: end on half a line, so the cut line shows
    // faded ("more above") instead of the words starting mid-sentence.
    final whole = (maxHeight / line).floorToDouble();
    final cap = maxHeight >= lines
        ? lines
        : whole >= 2
        ? (whole - 0.5) * line
        : maxHeight;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        const _Label(TalkCopy.you),
        ConstrainedBox(
          constraints: BoxConstraints(maxHeight: cap),
          child: TalkFadingScroll(
            child: Semantics(
              label: VoiceCopy.transcript,
              child: Text(transcript, style: style),
            ),
          ),
        ),
      ],
    );
  }
}

/// Voxa's reply as it arrives (all of it, also what is not spoken yet).
/// [current]: this turn's reply (ink); otherwise the last one (muted).
class _ReplyBlock extends StatelessWidget {
  const _ReplyBlock({
    required this.reply,
    required this.current,
    this.bounded = true,
  });

  final ValueListenable<String> reply;
  final bool current;

  /// Inside a height limit (scrolls itself); false inside a scroll.
  final bool bounded;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return ValueListenableBuilder<String>(
      valueListenable: reply,
      builder: (context, text, _) {
        assert(() {
          TalkDebug.replyBuilds++;
          return true;
        }());
        if (text.isEmpty) return const SizedBox.shrink();
        final words = Text(
          text,
          style: theme.textTheme.bodyLarge?.copyWith(
            color: current
                ? theme.colorScheme.onSurface
                : theme.colorScheme.onSurfaceVariant,
          ),
        );
        // The label stays put above the words; a long reply scrolls under
        // a fade at the top edge, newest words in view.
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            const _Label(TalkCopy.voxa),
            if (bounded)
              Flexible(child: TalkFadingScroll(child: words))
            else
              words,
          ],
        );
      },
    );
  }
}

/// A bottom-anchored scroll (newest words in view) that fades its top
/// edge over [AppSpacing.xl] only while words are hidden above it, so a
/// cut line reads as "more above", never as clipped text.
class TalkFadingScroll extends StatefulWidget {
  const TalkFadingScroll({super.key, required this.child});

  final Widget child;

  @override
  State<TalkFadingScroll> createState() => TalkFadingScrollState();
}

class TalkFadingScrollState extends State<TalkFadingScroll> {
  bool _hiddenAbove = false;

  /// Whether words are hidden above (the top edge fades).
  @visibleForTesting
  bool get hiddenAbove => _hiddenAbove;

  bool _onMetrics(ScrollMetrics metrics) {
    // Reversed: "after" is above the visible words.
    final hidden = metrics.extentAfter > 0;
    if (hidden != _hiddenAbove && mounted) {
      setState(() => _hiddenAbove = hidden);
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final surface = Theme.of(context).colorScheme.surface;
    // Its own layer: the mask repaints with each delta, nothing else.
    return RepaintBoundary(
      child: ShaderMask(
        blendMode: BlendMode.dstIn,
        // Only the mask's alpha counts: the surface token, see-through at
        // the very top when words are hidden above.
        shaderCallback: (bounds) => LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            _hiddenAbove ? surface.withValues(alpha: 0) : surface,
            surface,
          ],
          stops: [
            0,
            bounds.height <= 0
                ? 1
                : (AppSpacing.xl / bounds.height).clamp(0.0, 1.0),
          ],
        ).createShader(bounds),
        child: NotificationListener<ScrollMetricsNotification>(
          onNotification: (note) => _onMetrics(note.metrics),
          child: NotificationListener<ScrollUpdateNotification>(
            onNotification: (note) => _onMetrics(note.metrics),
            child: SingleChildScrollView(reverse: true, child: widget.child),
          ),
        ),
      ),
    );
  }
}

/// The one large control: Stop (56dp, the mic's size), inside the
/// listening ring while the mic is open, with its name under it.
class TalkStopControl extends StatelessWidget {
  const TalkStopControl({
    super.key,
    required this.listening,
    required this.onStop,
  });

  final bool listening;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    const size = Size.square(AppSizes.composerAction);
    final theme = Theme.of(context);
    return MergeSemantics(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          ListeningRing(
            active: listening,
            child: IconButton.filled(
              style: IconButton.styleFrom(fixedSize: size, minimumSize: size),
              tooltip: TalkCopy.stopTooltip,
              onPressed: onStop,
              icon: const Icon(Icons.stop_outlined),
            ),
          ),
          const SizedBox(height: AppSpacing.sm),
          ExcludeSemantics(
            child: Text(
              TalkCopy.stop,
              style: theme.textTheme.labelLarge?.copyWith(
                color: theme.colorScheme.onSurface,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// The serif line of a notice (also what is announced).
String noticeTitle(TalkState state) => switch (state.phase) {
  TalkPhase.error => switch (state.problem) {
    TalkProblem.networkRequired => TalkCopy.networkTitle,
    TalkProblem.recognizerFailed => TalkCopy.recognizerTitle,
    TalkProblem.tooLong => TalkCopy.tooLongTitle,
    TalkProblem.notLoaded => TalkCopy.notLoadedTitle,
    null => state.failure ?? TalkCopy.phaseLabel(TalkPhase.error),
  },
  TalkPhase.limit => AssistantScreen.limitReached,
  TalkPhase.unavailable => TalkCopy.unavailableTitle,
  TalkPhase.permission =>
    state.permanentlyDenied ? TalkCopy.blockedTitle : TalkCopy.permissionTitle,
  _ => TalkCopy.phaseLabel(state.phase),
};

/// Talk cannot go on: error, daily limit, unavailable or permission. One
/// icon, one serif line, an optional detail, and the next steps; never a
/// dead end ("Back to chat" is always there).
class TalkNotice extends ConsumerWidget {
  const TalkNotice({
    super.key,
    required this.conversationId,
    required this.onBack,
  });

  final String conversationId;
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final provider = talkViewModelProvider(conversationId);
    // Rebuilt only when what the notice shows changes (not on words or
    // the turn count).
    ref.watch(
      provider.select(
        (s) => (
          s.phase,
          s.problem,
          s.failure,
          s.retryAfterSeconds,
          s.limitResetsAt,
          s.permanentlyDenied,
          s.unavailable,
        ),
      ),
    );
    final state = ref.read(provider);
    final vm = ref.read(provider.notifier);
    final back = AppButton.secondary(
      label: TalkCopy.backToChat,
      onPressed: onBack,
    );
    final (String? message, List<Widget> actions) = switch (state.phase) {
      TalkPhase.error => (
        switch (state.problem) {
          TalkProblem.networkRequired => VoiceCopy.networkRequired,
          TalkProblem.recognizerFailed => VoiceCopy.failed,
          TalkProblem.tooLong => TalkCopy.tooLongMessage,
          TalkProblem.notLoaded => TalkCopy.notLoadedMessage,
          null => null,
        },
        [
          _RetryButton(
            key: ValueKey(state.retryAfterSeconds),
            waitSeconds: state.retryAfterSeconds ?? 0,
            onRetry: () => unawaited(vm.retry()),
          ),
          back,
        ],
      ),
      TalkPhase.limit => (
        _limitLine(context, ref, state.limitResetsAt),
        [AppButton.primary(label: TalkCopy.backToChat, onPressed: onBack)],
      ),
      TalkPhase.unavailable => (
        state.unavailable == TalkUnavailable.speechEngine
            ? TalkCopy.noSpeechEngine
            : VoiceCopy.unavailable,
        [
          AppButton.primary(
            label: TalkCopy.typeInstead,
            icon: Icons.keyboard_outlined,
            onPressed: vm.typeInstead,
          ),
          back,
        ],
      ),
      TalkPhase.permission =>
        state.permanentlyDenied
            ? (
                TalkCopy.blockedMessage,
                [
                  AppButton.primary(
                    label: VoiceCopy.openSettings,
                    onPressed: () => unawaited(vm.openSettings()),
                  ),
                  back,
                ],
              )
            : (
                VoiceCopy.permissionDenied,
                [
                  AppButton.primary(
                    label: TalkCopy.tryAgain,
                    onPressed: () => unawaited(vm.requestPermissionAgain()),
                  ),
                  back,
                ],
              ),
      _ => (null, [back]),
    };
    return Column(
      children: [
        Expanded(
          child: StateView(
            icon: state.unavailable == TalkUnavailable.speechEngine
                ? Icons.volume_off_outlined
                : TalkCopy.phaseIcon(state.phase),
            title: noticeTitle(state),
            message: message,
            isError: state.phase == TalkPhase.error,
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            AppSpacing.xl,
          ),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: AppSizes.formMaxWidth),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (var i = 0; i < actions.length; i++) ...[
                  if (i > 0) const SizedBox(height: AppSpacing.sm),
                  actions[i],
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }

  static String? _limitLine(
    BuildContext context,
    WidgetRef ref,
    DateTime? resetsAt,
  ) {
    if (resetsAt == null) return null;
    final now = ref.read(clockProvider)();
    return TalkCopy.limitReset(
      resetClock(context, resetsAt),
      resetHint(resetsAt, now),
    );
  }
}

/// Retry, disabled with a countdown while the server asks to wait (AI busy,
/// one reply at a time). Never retries by itself.
class _RetryButton extends StatefulWidget {
  const _RetryButton({
    super.key,
    required this.waitSeconds,
    required this.onRetry,
  });

  final int waitSeconds;
  final VoidCallback onRetry;

  @override
  State<_RetryButton> createState() => _RetryButtonState();
}

class _RetryButtonState extends State<_RetryButton> {
  Timer? _timer;
  late int _wait = widget.waitSeconds;

  @override
  void initState() {
    super.initState();
    if (_wait > 0) {
      _timer = Timer.periodic(TalkViewModel.countdownTick, (timer) {
        setState(() => _wait--);
        if (_wait <= 0) timer.cancel();
      });
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_wait <= 0) {
      return AppButton.primary(
        label: StateView.retryLabel,
        icon: Icons.refresh_outlined,
        onPressed: widget.onRetry,
      );
    }
    // Information, not a dead button: muted ink (AA), a 48dp row.
    final theme = Theme.of(context);
    final tone = theme.colorScheme.onSurfaceVariant;
    return ConstrainedBox(
      constraints: const BoxConstraints(minHeight: AppSizes.buttonHeight),
      child: Semantics(
        liveRegion: false,
        label: TalkCopy.retryIn(_wait),
        child: ExcludeSemantics(
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(
                Icons.schedule_outlined,
                size: scaledIconSize(context, AppSizes.iconSm),
                color: tone,
              ),
              const SizedBox(width: AppSpacing.sm),
              Flexible(
                child: Text(
                  TalkCopy.retryIn(_wait),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.labelLarge?.copyWith(color: tone),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

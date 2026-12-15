import 'dart:async';

import 'package:flutter/semantics.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/presentation/providers/talk_view_model.dart';
import 'package:voxa/presentation/screens/talk/talk_copy.dart';
import 'package:voxa/presentation/screens/talk/talk_parts.dart';
import 'package:voxa/presentation/screens/voice/voice_controls.dart';
import 'package:voxa/widgets/app_dialog.dart';
import 'package:voxa/widgets/app_toast.dart';

/// Talk mode (spec 011): a full-screen, hands-free voice loop over one chat.
/// Listening, Thinking and Speaking each show an icon and a line of text,
/// are announced, and give one light haptic. A tap anywhere while Voxa
/// thinks or speaks interrupts it and listens. Stop (the one large control)
/// and the app bar's back go back to the chat, which shows every turn.
///
/// Rebuilds: the screen follows the phase only; the live words and the
/// reply rebuild only their own text (spec 011 AC16).
class TalkScreen extends ConsumerStatefulWidget {
  const TalkScreen({super.key, required this.conversationId});

  final String conversationId;

  /// Debug-only build counter for the rebuild-scope test (the parts count
  /// in [TalkDebug]).
  @visibleForTesting
  static int debugScreenBuilds = 0;

  @override
  ConsumerState<TalkScreen> createState() => _TalkScreenState();
}

class _TalkScreenState extends ConsumerState<TalkScreen> {
  late final AppLifecycleListener _lifecycle;
  bool _leaving = false;

  TalkViewModel get _vm =>
      ref.read(talkViewModelProvider(widget.conversationId).notifier);

  @override
  void initState() {
    super.initState();
    _lifecycle = AppLifecycleListener(
      onStateChange: (state) => _vm.onLifecycleChanged(state),
    );
    // After the first frame: the checks may show a dialog or the OS prompt.
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_vm.start());
    });
  }

  @override
  void dispose() {
    _lifecycle.dispose();
    super.dispose();
  }

  /// Back to the chat below (or to it, when Talk was opened directly).
  void _leave([TalkExit result = TalkExit.stopped]) {
    if (_leaving || !mounted) return;
    _leaving = true;
    if (context.canPop()) {
      context.pop(result);
    } else {
      context.go(AppRoutes.chatPath(widget.conversationId));
    }
  }

  void _onPhase(TalkPhase? previous, TalkPhase next) {
    if (previous == next) return;
    // Silent when the system turns haptics off.
    unawaited(HapticFeedback.lightImpact());
    final state = ref.read(talkViewModelProvider(widget.conversationId));
    final isError = next == TalkPhase.error;
    unawaited(
      SemanticsService.sendAnnouncement(
        View.of(context),
        announcementFor(state),
        Directionality.of(context),
        assertiveness: isError ? Assertiveness.assertive : Assertiveness.polite,
      ),
    );
    if (next == TalkPhase.rationale) unawaited(_showRationale());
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
    unawaited(_vm.onRationaleResult(accepted: accepted));
  }

  void _onExit(TalkExit? previous, TalkExit? exit) {
    if (exit == null || previous != null) return;
    switch (exit) {
      case TalkExit.silence:
        AppToast.info(context, TalkCopy.silenceEnded);
      case TalkExit.turnCap:
        AppToast.info(context, TalkCopy.turnCapEnded);
      case TalkExit.image:
        AppToast.info(context, TalkCopy.imageInChat);
      case TalkExit.stopped ||
          TalkExit.background ||
          TalkExit.typeInstead ||
          TalkExit.notNow ||
          TalkExit.gone:
        break;
    }
    _leave(exit);
  }

  @override
  Widget build(BuildContext context) {
    assert(() {
      TalkScreen.debugScreenBuilds++;
      return true;
    }());
    final provider = talkViewModelProvider(widget.conversationId);
    ref.listen(provider.select((s) => s.phase), _onPhase);
    ref.listen<TalkExit?>(provider.select((s) => s.exit), _onExit);
    final phase = ref.watch(provider.select((s) => s.phase));
    final inLoop =
        phase.inLoop ||
        phase == TalkPhase.checking ||
        phase == TalkPhase.rationale;
    return Scaffold(
      appBar: AppBar(
        leading: IconButton(
          tooltip: TalkCopy.backToChat,
          onPressed: _vm.stop,
          icon: const Icon(Icons.arrow_back_outlined),
        ),
        title: const Text(TalkCopy.title),
      ),
      body: SafeArea(
        // The loop spans the screen (a tap anywhere interrupts) and centers
        // its own column; notices keep the content width.
        child: inLoop
            ? TalkLoopView(
                conversationId: widget.conversationId,
                phase: phase,
                onInterrupt: _vm.interrupt,
                onStop: _vm.stop,
              )
            : Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    maxWidth: AppSizes.contentMaxWidth,
                  ),
                  child: TalkNotice(
                    conversationId: widget.conversationId,
                    onBack: _vm.stop,
                  ),
                ),
              ),
      ),
    );
  }
}

/// What a screen reader hears when [state]'s phase starts.
String announcementFor(TalkState state) => switch (state.phase) {
  // The notices name the problem (assertive for errors, see _onPhase).
  TalkPhase.error ||
  TalkPhase.limit ||
  TalkPhase.unavailable ||
  TalkPhase.permission => noticeTitle(state),
  TalkPhase.speaking || TalkPhase.thinking =>
    '${TalkCopy.phaseLabel(state.phase)}. '
        '${TalkCopy.phaseHint(state.phase)}',
  _ => TalkCopy.phaseLabel(state.phase),
};

import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_motion.dart';
import 'package:voxa/core/theme/app_sizes.dart';
import 'package:voxa/core/theme/app_spacing.dart';
import 'package:voxa/presentation/providers/voice_view_model.dart';
import 'package:voxa/widgets/app_button.dart';

/// The Assistant's voice copy, in one place for the screen and tests.
abstract final class VoiceCopy {
  static const String startVoice = 'Start voice input';
  static const String stopListening = 'Stop listening';
  static const String startingVoice = 'Starting voice input';
  static const String finishingVoice = 'Finishing voice input';
  static const String voiceAfterReply =
      'Voice input, available after the reply';
  static const String voiceUnavailable = 'Voice input unavailable';
  static const String listening = 'Listening';
  static const String listeningPlaceholder = 'Listening…';
  static const String transcript = 'What you said so far';
  static const String speaking = 'Assistant is speaking';
  static const String speakingLine = 'Reading the reply aloud';
  static const String stopSpeaking = 'Stop';
  static const String stopSpeakingTooltip = 'Stop reading aloud';
  static const String readAloudOn = 'Read replies aloud: on';
  static const String readAloudOff = 'Read replies aloud: off';
  static const String readAloudLabel = 'Read replies aloud';
  static const String readAloudEnabled = 'Replies will be read aloud';
  static const String readAloudDisabled = "Replies won't be read aloud";
  static const String youSaid = 'You said';

  static const String rationaleTitle = 'Talk to Voxa';
  static const String rationaleMessage =
      'Voxa listens only while the mic is on or Talk is open, and your '
      'device’s speech service turns what you say into a message. Voxa '
      'never stores audio. Your device will ask for permission next.';
  static const String rationaleContinue = 'Continue';
  static const String rationaleNotNow = 'Not now';

  static const String noSpeech = "Didn't catch that. Try again.";
  static const String networkRequired =
      'Voice input needs an internet connection right now. You can type '
      'your message instead.';
  static const String unavailable =
      "Voice input isn't available on this device. You can type your "
      'message instead.';
  static const String failed =
      'Voice input stopped. Try again, or type your message.';
  static const String permissionDenied =
      'Voice input needs the microphone. You can type your message instead.';
  static const String permanentlyDenied =
      'Microphone access is off for Voxa. Turn it on in Settings to use '
      'voice input.';
  static const String openSettings = 'Open settings';
  static const String tooLong =
      'That was over 4,000 characters, so it’s in the text box. Shorten '
      'it, then send.';
}

/// What the mic button shows. Each mode differs by icon or shape, not only
/// by color.
enum MicMode {
  /// Mic icon: tap to talk.
  idle,

  /// Spinner: checking or asking for the permission.
  starting,

  /// Stop icon inside a pulsing ring (a static ring with reduced motion).
  listening,

  /// Spinner: the microphone closed, waiting for the final words.
  finishing,

  /// Greyed mic: a reply is pending.
  disabled,

  /// Mic-off icon on a neutral tone; tapping explains why.
  unavailable,
}

MicMode micModeFor(
  VoicePhase phase, {
  required bool unavailable,
  required bool awaitingReply,
}) => switch (phase) {
  VoicePhase.listening => MicMode.listening,
  // The rationale dialog covers the screen: the mic keeps its idle look.
  VoicePhase.rationale => MicMode.idle,
  VoicePhase.requestingPermission => MicMode.starting,
  VoicePhase.finalizing => MicMode.finishing,
  VoicePhase.sending => MicMode.disabled,
  VoicePhase.idle || VoicePhase.speaking =>
    unavailable
        ? MicMode.unavailable
        : awaitingReply
        ? MicMode.disabled
        : MicMode.idle,
};

/// The composer's big mic (56dp, the size of the text field).
class MicButton extends StatelessWidget {
  const MicButton({super.key, required this.mode, required this.onPressed});

  final MicMode mode;
  final VoidCallback onPressed;

  static String tooltipFor(MicMode mode) => switch (mode) {
    MicMode.idle => VoiceCopy.startVoice,
    MicMode.starting => VoiceCopy.startingVoice,
    MicMode.listening => VoiceCopy.stopListening,
    MicMode.finishing => VoiceCopy.finishingVoice,
    MicMode.disabled => VoiceCopy.voiceAfterReply,
    MicMode.unavailable => VoiceCopy.voiceUnavailable,
  };

  @override
  Widget build(BuildContext context) {
    const size = Size.square(AppSizes.composerAction);
    final style = IconButton.styleFrom(fixedSize: size, minimumSize: size);
    final tooltip = MicButton.tooltipFor(mode);
    final Widget button = switch (mode) {
      MicMode.idle => IconButton.filled(
        style: style,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: const Icon(Icons.mic_none_outlined),
      ),
      MicMode.starting || MicMode.finishing => Semantics(
        value: AppButton.loadingValue,
        child: IconButton.filled(
          style: style,
          tooltip: tooltip,
          // Taps are ignored by the view model while busy.
          onPressed: onPressed,
          icon: const InlineSpinner(),
        ),
      ),
      MicMode.listening => IconButton.filled(
        style: style,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: const Icon(Icons.stop_outlined),
      ),
      MicMode.disabled => IconButton.filled(
        style: style,
        tooltip: tooltip,
        onPressed: null,
        icon: const Icon(Icons.mic_none_outlined),
      ),
      MicMode.unavailable => IconButton.filledTonal(
        style: style,
        tooltip: tooltip,
        onPressed: onPressed,
        icon: const Icon(Icons.mic_off_outlined),
      ),
    };
    return ListeningRing(active: mode == MicMode.listening, child: button);
  }
}

/// The listening ring around a 56dp voice control (the composer's mic, the
/// Talk view's Stop): a `primaryContainer` circle that pulses to
/// [AppSizes.micRing] over the skeleton cycle, static at that size with
/// reduced motion. Nothing extra while [active] is false.
class ListeningRing extends StatefulWidget {
  const ListeningRing({super.key, required this.active, required this.child});

  final bool active;
  final Widget child;

  @override
  State<ListeningRing> createState() => _ListeningRingState();
}

class _ListeningRingState extends State<ListeningRing>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse = AnimationController(
    vsync: this,
    duration: AppMotion.tokens.skeletonCycle,
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _syncPulse();
  }

  @override
  void didUpdateWidget(ListeningRing oldWidget) {
    super.didUpdateWidget(oldWidget);
    _syncPulse();
  }

  void _syncPulse() {
    final pulse = widget.active && !AppMotion.reduced(context);
    if (pulse && !_pulse.isAnimating) {
      unawaited(_pulse.repeat(reverse: true));
    } else if (!pulse && _pulse.isAnimating) {
      _pulse.stop();
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!widget.active) return widget.child;
    final scheme = Theme.of(context).colorScheme;
    const size = Size.square(AppSizes.composerAction);
    const widest = AppSizes.micRing / AppSizes.composerAction;
    final reduced = AppMotion.reduced(context);
    final ring = IgnorePointer(
      child: DecoratedBox(
        decoration: BoxDecoration(
          color: scheme.primaryContainer,
          shape: BoxShape.circle,
        ),
        child: SizedBox.fromSize(size: size),
      ),
    );
    return Stack(
      alignment: Alignment.center,
      clipBehavior: Clip.none,
      children: [
        if (reduced)
          Transform.scale(scale: widest, child: ring)
        else
          // Its own layer: the pulse repaints the ring only, never the
          // controls next to it, and never lays anything out.
          RepaintBoundary(
            child: ScaleTransition(
              scale: _pulse.drive(
                Tween<double>(
                  begin: 1,
                  end: widest,
                ).chain(CurveTween(curve: AppMotion.of(context).standard)),
              ),
              child: ring,
            ),
          ),
        widget.child,
      ],
    );
  }
}

/// Above the composer: the live transcript while listening, or "Reading the
/// reply aloud" with Stop while speaking. Nothing otherwise.
class VoiceStatusPanel extends StatelessWidget {
  const VoiceStatusPanel({
    super.key,
    required this.voice,
    required this.maxHeight,
    required this.onStopSpeaking,
  });

  final VoiceState voice;

  /// The most height the panel may take (it scrolls inside).
  final double maxHeight;
  final VoidCallback onStopSpeaking;

  @override
  Widget build(BuildContext context) {
    final Widget child;
    if (voice.capturing) {
      child = _ListeningPanel(
        key: const ValueKey('listening'),
        transcript: voice.transcript,
        maxHeight: maxHeight,
      );
    } else if (voice.phase == VoicePhase.speaking) {
      child = _SpeakingPanel(
        key: const ValueKey('speaking'),
        maxHeight: maxHeight,
        onStop: onStopSpeaking,
      );
    } else {
      child = const SizedBox.shrink(key: ValueKey('none'));
    }
    return AnimatedSwitcher(
      duration: AppMotion.resolve(context, AppMotion.of(context).medium),
      child: child,
    );
  }
}

class _PanelFrame extends StatelessWidget {
  const _PanelFrame({required this.maxHeight, required this.child});

  final double maxHeight;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return ColoredBox(
      color: Theme.of(context).colorScheme.surfaceContainer,
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: maxHeight),
        child: SingleChildScrollView(
          // The newest words stay in view; older lines scroll up.
          reverse: true,
          padding: const EdgeInsets.symmetric(
            horizontal: AppSpacing.lg,
            vertical: AppSpacing.md,
          ),
          child: child,
        ),
      ),
    );
  }
}

class _ListeningPanel extends StatelessWidget {
  const _ListeningPanel({
    super.key,
    required this.transcript,
    required this.maxHeight,
  });

  final String transcript;
  final double maxHeight;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final style = theme.textTheme.bodyLarge!;
    final empty = transcript.trim().isEmpty;
    final lines =
        MediaQuery.textScalerOf(context).scale(style.fontSize!) *
        style.height! *
        AppSizes.transcriptMaxLines;
    return _PanelFrame(
      maxHeight: maxHeight < lines + 2 * AppSpacing.md
          ? maxHeight
          : lines + 2 * AppSpacing.md,
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Announced once when listening starts (not on every word).
          Semantics(
            liveRegion: true,
            label: VoiceCopy.listening,
            child: ExcludeSemantics(
              child: Icon(
                Icons.graphic_eq_outlined,
                color: theme.colorScheme.primary,
                size: scaledIconSize(context, AppSizes.iconMd),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: empty
                ? ExcludeSemantics(
                    child: Text(
                      VoiceCopy.listeningPlaceholder,
                      style: style.copyWith(
                        color: theme.colorScheme.onSurfaceVariant,
                      ),
                    ),
                  )
                : Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      // The state stays named in text once words arrive
                      // (not only by the mic's ring and icon).
                      ExcludeSemantics(
                        child: Text(
                          VoiceCopy.listening,
                          style: theme.textTheme.labelLarge?.copyWith(
                            color: theme.colorScheme.primary,
                          ),
                        ),
                      ),
                      const SizedBox(height: AppSpacing.xs),
                      Semantics(
                        label: VoiceCopy.transcript,
                        child: Text(
                          transcript,
                          style: style.copyWith(
                            color: theme.colorScheme.onSurface,
                          ),
                        ),
                      ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

class _SpeakingPanel extends StatelessWidget {
  const _SpeakingPanel({
    super.key,
    required this.maxHeight,
    required this.onStop,
  });

  final double maxHeight;
  final VoidCallback onStop;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return _PanelFrame(
      maxHeight: maxHeight,
      child: Row(
        children: [
          Semantics(
            liveRegion: true,
            label: VoiceCopy.speaking,
            child: ExcludeSemantics(
              child: Icon(
                Icons.volume_up_outlined,
                color: theme.colorScheme.primary,
                size: scaledIconSize(context, AppSizes.iconMd),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.md),
          Expanded(
            child: ExcludeSemantics(
              child: Text(
                VoiceCopy.speakingLine,
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: theme.colorScheme.onSurfaceVariant,
                ),
              ),
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          Tooltip(
            message: VoiceCopy.stopSpeakingTooltip,
            child: TextButton(
              onPressed: onStop,
              child: const Text(VoiceCopy.stopSpeaking),
            ),
          ),
        ],
      ),
    );
  }
}

/// The app bar switch for reading replies aloud: speaker icon when on,
/// muted speaker when off (shape, not only color).
class ReadAloudToggle extends StatelessWidget {
  const ReadAloudToggle({
    super.key,
    required this.enabled,
    required this.onPressed,
  });

  final bool enabled;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    // One node: a toggle button announced with its on/off state.
    return MergeSemantics(
      child: Semantics(
        toggled: enabled,
        child: IconButton(
          isSelected: enabled,
          tooltip: enabled ? VoiceCopy.readAloudOn : VoiceCopy.readAloudOff,
          onPressed: onPressed,
          icon: const Icon(Icons.volume_off_outlined),
          selectedIcon: const Icon(Icons.volume_up_outlined),
        ),
      ),
    );
  }
}

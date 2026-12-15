import 'package:material_ui/material_ui.dart';
import 'package:voxa/presentation/providers/talk_view_model.dart';
import 'package:voxa/presentation/screens/voice/voice_controls.dart';

/// Talk mode's copy, in one place for the screen and tests. Sentence case,
/// no exclamation marks (DESIGN_SYSTEM.md §1).
abstract final class TalkCopy {
  static const String title = 'Talk';

  /// The Assistant's app bar action.
  static const String action = 'Talk';

  static const String backToChat = 'Back to chat';
  static const String stop = 'Stop';
  static const String stopTooltip = 'Stop Talk and go back to the chat';
  static const String typeInstead = 'Type instead';
  static const String tryAgain = 'Try again';

  static const String you = 'You';
  static const String voxa = 'Voxa';

  /// The empty transcript (an empty state: the serif line).
  static const String emptyPrompt = 'Go ahead, I’m listening';
  static const String emptyChecking = 'Getting the microphone ready';

  /// The tap-anywhere action for screen readers.
  static const String interruptHint = 'interrupt and speak';

  static String turnsLeft(int left) =>
      left == 1 ? '1 turn left today' : '$left turns left today';

  // Toasts when Talk closes itself.
  static const String silenceEnded = 'Talk ended, I did not hear anything';
  static const String turnCapEnded =
      'Talk ended after ${TalkViewModel.maxTurns} turns. Start it again to '
      'keep going.';
  static const String imageInChat =
      'Images are made in the chat. Yours is on its way.';

  // Notices.
  static const String unavailableTitle = 'Talk isn’t available';
  static const String noSpeechEngine =
      'This device can’t read replies aloud. You can type your message '
      'instead.';
  static const String permissionTitle = 'Talk needs the microphone';
  static const String blockedTitle = 'The microphone is off for Voxa';
  static const String blockedMessage =
      'Turn it on in Settings to use Talk. You can still type in the chat.';
  static const String networkTitle = 'Voice needs a connection';
  static const String recognizerTitle = 'Listening stopped';
  static const String tooLongTitle = 'That was too long to send';
  static const String tooLongMessage =
      'Try a shorter question, or type it in the chat.';
  static const String notLoadedTitle = 'Couldn’t load this chat';
  static const String notLoadedMessage = 'Check your connection and try again.';

  static String retryIn(int seconds) => 'Try again in $seconds s';

  /// "Replies start again at 01:00, in about 3 hours." (the chat's limit
  /// wording, after "Daily limit reached.").
  static String limitReset(String at, String hint) =>
      'Replies start again at $at, $hint.';

  /// The phase line under the status icon.
  static String phaseLabel(TalkPhase phase) => switch (phase) {
    TalkPhase.checking || TalkPhase.rationale => 'Getting ready',
    TalkPhase.listening => VoiceCopy.listening,
    TalkPhase.thinking => 'Thinking',
    TalkPhase.speaking => 'Speaking',
    TalkPhase.finishing => 'Finishing the last reply',
    TalkPhase.error => 'Talk stopped',
    TalkPhase.limit => 'Daily limit reached',
    TalkPhase.unavailable => unavailableTitle,
    TalkPhase.permission => permissionTitle,
  };

  /// What to do now, under the phase line.
  static String phaseHint(TalkPhase phase) => switch (phase) {
    TalkPhase.listening => 'Speak when you’re ready',
    TalkPhase.thinking => 'Tap to ask something else',
    TalkPhase.speaking => 'Tap to interrupt',
    TalkPhase.finishing => 'Your question goes next',
    _ => 'One moment',
  };

  static IconData phaseIcon(TalkPhase phase) => switch (phase) {
    TalkPhase.checking || TalkPhase.rationale => Icons.hourglass_empty_outlined,
    TalkPhase.listening => Icons.mic_none_outlined,
    TalkPhase.thinking => Icons.pending_outlined,
    TalkPhase.speaking => Icons.volume_up_outlined,
    TalkPhase.finishing => Icons.hourglass_bottom_outlined,
    TalkPhase.error => Icons.cloud_off_outlined,
    TalkPhase.limit => Icons.schedule_outlined,
    TalkPhase.unavailable || TalkPhase.permission => Icons.mic_off_outlined,
  };
}

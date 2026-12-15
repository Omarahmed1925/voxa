import 'package:material_ui/material_ui.dart';
import 'package:voxa/presentation/screens/talk/talk_copy.dart';
import 'package:voxa/widgets/app_button.dart';

/// The Assistant's app bar entry to Talk: an outlined icon with the label
/// "Talk" (48dp, a tertiary button). From 1.3x text only the icon shows,
/// so the screen title keeps its room; the name stays in its tooltip, which
/// is also its screen-reader label.
class TalkAction extends StatelessWidget {
  const TalkAction({super.key, required this.onPressed});

  final VoidCallback onPressed;

  /// Above this text scale the label would crowd the title.
  static const double labelMaxTextScale = 1.3;

  @override
  Widget build(BuildContext context) {
    final large = MediaQuery.textScalerOf(context).scale(1) > labelMaxTextScale;
    if (large) {
      return AppIconButton(
        icon: Icons.record_voice_over_outlined,
        tooltip: TalkCopy.action,
        onPressed: onPressed,
      );
    }
    return AppButton.tertiary(
      label: TalkCopy.action,
      icon: Icons.record_voice_over_outlined,
      onPressed: onPressed,
    );
  }
}

import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/theme/app_spacing.dart';

/// The one title pattern of the auth screens: brand name, then a headline
/// that says what this screen does.
class AuthHeader extends StatelessWidget {
  const AuthHeader({super.key, required this.headline});

  final String headline;

  @override
  Widget build(BuildContext context) {
    final textTheme = Theme.of(context).textTheme;
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        Text(
          AppConfig.appName,
          style: textTheme.displayMedium,
          textAlign: TextAlign.center,
        ),
        const SizedBox(height: AppSpacing.small),
        Semantics(
          header: true,
          child: Text(
            headline,
            style: textTheme.titleLarge,
            textAlign: TextAlign.center,
          ),
        ),
      ],
    );
  }
}

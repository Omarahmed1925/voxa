import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_theme.dart';
import 'package:voxa/core/theme/font_licenses.dart';
import 'package:voxa/dev/design_specimen_screen.dart';
import 'package:voxa/widgets/app_skeleton.dart';

/// Development entry point for the design specimen:
/// `flutter run -t lib/dev/main_specimen.dart`
/// (optionally `--dart-define=SPECIMEN_SECTION=3`). The release app is built
/// from `lib/main.dart`, which never imports `lib/dev/`.
void main() {
  if (kReleaseMode) {
    throw StateError('The design specimen is a development tool only.');
  }
  registerFontLicenses();
  runApp(const SpecimenApp());
}

class SpecimenApp extends StatelessWidget {
  const SpecimenApp({super.key});

  static const int _initialSection = int.fromEnvironment('SPECIMEN_SECTION');

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Voxa design specimen',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      builder: appSkeletonConfig,
      home: const DesignSpecimenScreen(initialSection: _initialSection),
    );
  }
}

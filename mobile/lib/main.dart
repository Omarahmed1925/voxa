import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/app.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/config/release_config.dart';
import 'package:voxa/core/error/error_reporting.dart';
import 'package:voxa/core/theme/font_licenses.dart';
import 'package:voxa/presentation/screens/release_config_error_app.dart';

void main() {
  registerFontLicenses();
  ErrorReporting.install();
  // Fail fast (spec 010 round 2): a release build without its HTTPS backend
  // URL shows what is wrong instead of an app that cannot connect.
  if (kReleaseMode) {
    final problem = releaseUrlProblem(
      apiBaseUrl: AppConfig.apiBaseUrl,
      privacyPolicyUrl: AppConfig.privacyPolicyUrl,
    );
    if (problem != null) {
      runApp(ReleaseConfigErrorApp(problem: problem));
      return;
    }
  }
  runApp(const ProviderScope(child: VoxaApp()));
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/app.dart';
import 'package:voxa/core/error/error_reporting.dart';
import 'package:voxa/core/theme/font_licenses.dart';

void main() {
  registerFontLicenses();
  ErrorReporting.install();
  runApp(const ProviderScope(child: VoxaApp()));
}

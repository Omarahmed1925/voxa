import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/app.dart';
import 'package:voxa/core/theme/font_licenses.dart';

void main() {
  registerFontLicenses();
  runApp(const ProviderScope(child: VoxaApp()));
}

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/router/app_router.dart';
import 'package:voxa/core/theme/app_theme.dart';
import 'package:voxa/widgets/app_skeleton.dart';

class VoxaApp extends ConsumerWidget {
  const VoxaApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    return MaterialApp.router(
      title: AppConfig.appName,
      debugShowCheckedModeBanner: false,
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: ThemeMode.system,
      builder: appSkeletonConfig,
      routerConfig: ref.watch(appRouterProvider),
    );
  }
}

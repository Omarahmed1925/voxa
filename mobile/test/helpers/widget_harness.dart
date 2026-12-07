import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/theme/app_theme.dart';
import 'package:voxa/widgets/app_skeleton.dart';
import 'package:voxa/widgets/app_toast.dart';

/// Pumps [child] in a themed app, the same way `VoxaApp` builds (theme,
/// skeleton config), with the given text scale, motion setting and theme.
/// [wrap] wraps the whole app (e.g. in a `ProviderScope`).
Future<void> pumpThemed(
  WidgetTester tester,
  Widget child, {
  double textScale = 1.0,
  bool reduceMotion = false,
  bool dark = false,
  bool wrapInScaffold = true,
  Widget Function(Widget app)? wrap,
  GoRouter? router,
}) async {
  addTearDown(AppToast.dismissAll);
  Widget builder(BuildContext context, Widget? inner) => MediaQuery(
    data: MediaQuery.of(context).copyWith(
      textScaler: TextScaler.linear(textScale),
      disableAnimations: reduceMotion,
    ),
    child: Builder(builder: (context) => appSkeletonConfig(context, inner)),
  );
  if (router != null) {
    final routed = MaterialApp.router(
      theme: AppTheme.light,
      darkTheme: AppTheme.dark,
      themeMode: dark ? ThemeMode.dark : ThemeMode.light,
      builder: builder,
      routerConfig: router,
    );
    await tester.pumpWidget(wrap == null ? routed : wrap(routed));
    return;
  }
  final app = MaterialApp(
    theme: AppTheme.light,
    darkTheme: AppTheme.dark,
    themeMode: dark ? ThemeMode.dark : ThemeMode.light,
    builder: (context, inner) => MediaQuery(
      data: MediaQuery.of(context).copyWith(
        textScaler: TextScaler.linear(textScale),
        disableAnimations: reduceMotion,
      ),
      child: Builder(builder: (context) => appSkeletonConfig(context, inner)),
    ),
    home: wrapInScaffold ? Scaffold(body: child) : child,
  );
  // [wrap] puts e.g. a ProviderScope above the app.
  await tester.pumpWidget(wrap == null ? app : wrap(app));
}

/// Sets the test window to [size] logical pixels for the rest of the test.
void useWindow(WidgetTester tester, Size size) {
  tester.view.physicalSize = size;
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
}

/// The overflow matrix of visual-review.md §4: 320dp phone and a tablet,
/// at 1.0 and 2.0 text, light and dark.
const List<Size> overflowSizes = [Size(320, 640), Size(1280, 800)];
const List<double> overflowScales = [1.0, 2.0];

/// A 100-character title and an unbroken long word, for overflow tests.
final String longTitle = List.filled(10, 'Lisbon tr ').join();
final String longWord = 'Supercalifragilistic' * 5;

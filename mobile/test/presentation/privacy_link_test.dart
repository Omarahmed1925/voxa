import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/presentation/legal/privacy_link.dart';
import 'package:voxa/presentation/screens/home_screen.dart';
import 'package:voxa/presentation/screens/profile_screen.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';
import '../helpers/widget_harness.dart';

/// Spec 010 round 2 (store review HIGH): the privacy policy is reachable in
/// the app at any time, from Profile and from Create account, not only from
/// the one-time AI consent screen.
void main() {
  late List<Uri> opened;
  late bool browserWorks;

  setUp(() {
    opened = [];
    browserWorks = true;
  });

  Future<AppHarness> pumpApp(
    WidgetTester tester, {
    bool signedIn = true,
  }) async {
    final app = signedIn
        ? AppHarness(
            storage: InMemoryTokenStorage(
              accessToken: 'A1',
              refreshToken: 'R1',
            ),
          )
        : AppHarness();
    await app.pump(
      tester,
      overrides: [
        urlOpenerProvider.overrideWithValue((url) async {
          opened.add(url);
          return browserWorks;
        }),
      ],
    );
    return app;
  }

  /// Profile is a lazy list: scroll until the row is built and on screen.
  Future<void> showRow(WidgetTester tester) async {
    await tester.scrollUntilVisible(
      find.text(PrivacyLink.label),
      200,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.pump();
  }

  Future<void> openProfile(WidgetTester tester) async {
    await tester.tap(find.byTooltip(HomeScreen.profileTooltip));
    await AppHarness.settle(tester);
    expect(find.byType(ProfileScreen), findsOne);
  }

  testWidgets('Profile has a "Privacy policy" row that opens the policy', (
    tester,
  ) async {
    await pumpApp(tester);
    await openProfile(tester);

    await showRow(tester);
    final row = find.widgetWithText(ListTile, PrivacyLink.label);
    expect(
      tester.getSize(row).height,
      greaterThanOrEqualTo(48),
      reason: '48dp target',
    );
    await tester.tap(row);
    await AppHarness.settle(tester);
    expect(opened, [Uri.parse(AppConfig.privacyPolicyUrl)]);
    expect(find.text(PrivacyLink.failed), findsNothing);
  });

  testWidgets('Profile: when nothing can open it, a toast says so', (
    tester,
  ) async {
    browserWorks = false;
    await pumpApp(tester);
    await openProfile(tester);
    await showRow(tester);
    final row = find.widgetWithText(ListTile, PrivacyLink.label);
    await tester.tap(row);
    await AppHarness.settle(tester);
    expect(find.text(PrivacyLink.failed), findsOne);
  });

  testWidgets('Create account links the privacy policy before sign-up', (
    tester,
  ) async {
    await pumpApp(tester, signedIn: false);
    await tester.tap(find.text('Sign up'));
    await AppHarness.settle(tester);
    expect(find.widgetWithText(FilledButton, 'Create account'), findsOne);

    final link = find.text(PrivacyLink.label);
    await tester.ensureVisible(link);
    await tester.pump();
    await tester.tap(link);
    await AppHarness.settle(tester);
    expect(opened, [Uri.parse(AppConfig.privacyPolicyUrl)]);
  });

  group('fits (visual-review.md §4)', () {
    for (final size in overflowSizes) {
      for (final scale in overflowScales) {
        testWidgets('Profile at $size, text x$scale', (tester) async {
          useWindow(tester, size);
          tester.platformDispatcher.textScaleFactorTestValue = scale;
          addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
          await pumpApp(tester);
          await openProfile(tester);
          await showRow(tester);
          expect(tester.takeException(), isNull);
        });
      }
    }
  });
}

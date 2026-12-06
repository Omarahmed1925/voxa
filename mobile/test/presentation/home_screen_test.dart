import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/app_exception.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

void main() {
  late AppHarness app;

  Future<void> pumpHome(WidgetTester tester) async {
    app = AppHarness(
      storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
    );
    await app.pump(tester);
  }

  testWidgets('greets the user by display name', (tester) async {
    await pumpHome(tester);

    expect(find.text('Hi, Omar'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Log out'), findsOneWidget);
  });

  testWidgets('Log out revokes the token, clears storage, shows Login', (
    tester,
  ) async {
    await pumpHome(tester);

    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await AppHarness.settle(tester);

    expect(app.remote.logoutCalls, ['R1']);
    expect(app.storage.refreshToken, isNull);
    expect(app.storage.accessToken, isNull);
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    // A normal logout shows no "session ended" notice.
    expect(
      find.text('Your session has ended. Please log in again.'),
      findsNothing,
    );
  });

  testWidgets('Log out still logs out when the server is unreachable', (
    tester,
  ) async {
    await pumpHome(tester);
    app.remote.onLogout = (_) async =>
        throw const NetworkException(message: 'offline');

    await tester.tap(find.widgetWithText(FilledButton, 'Log out'));
    await AppHarness.settle(tester);

    expect(app.storage.refreshToken, isNull);
    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
  });
}

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/presentation/screens/splash_screen.dart';
import 'package:voxa/widgets/state_view.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';

const _networkError = NetworkException(
  message: ErrorInterceptor.networkMessage,
);

Finder get _retry => find.text(StateView.retryLabel);

void main() {
  test('error texts are written for users, not developers', () {
    expect(SplashScreen.errorTitle, "Couldn't connect to Voxa");
    expect(
      ErrorInterceptor.networkMessage,
      "Can't connect. Check your internet connection and try again.",
    );
    expect(ErrorInterceptor.networkMessage, isNot(contains('backend')));
  });

  testWidgets('shows loading while checking the backend', (tester) async {
    final app = AppHarness(health: FakeHealthRepo());
    await app.pump(tester);

    expect(find.text('Voxa'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Connecting…'), findsOneWidget);
  });

  testWidgets('health failure: readable error + Retry, no auto-retry', (
    tester,
  ) async {
    final app = AppHarness(health: FakeHealthRepo());
    await app.pump(tester);

    app.health.calls.single.completeError(_networkError);
    await AppHarness.settle(tester);

    expect(find.text(SplashScreen.errorTitle), findsOneWidget);
    // The body does not repeat the title's "can't connect".
    expect(find.text(SplashScreen.networkMessage), findsOneWidget);
    expect(find.byType(StateView), findsOneWidget);
    expect(_retry, findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
    await tester.pump(const Duration(seconds: 5));
    expect(app.health.calls, hasLength(1));
    expect(_retry, findsOneWidget);
  });

  testWidgets('Retry shows loading, then continues once the backend is back', (
    tester,
  ) async {
    final app = AppHarness(health: FakeHealthRepo());
    await app.pump(tester);
    app.health.calls.single.completeError(_networkError);
    await AppHarness.settle(tester);

    await tester.tap(_retry);
    await tester.pump();

    expect(app.health.calls, hasLength(2));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text(SplashScreen.errorTitle), findsNothing);

    app.health.calls.last.complete(FakeHealthRepo.healthy);
    await AppHarness.settle(tester);

    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
  });

  testWidgets('never shows raw text for errors that are not AppException', (
    tester,
  ) async {
    final app = AppHarness(health: FakeHealthRepo());
    await app.pump(tester);

    app.health.calls.single.completeError(StateError('internal detail'));
    await AppHarness.settle(tester);

    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('internal detail'), findsNothing);
    expect(find.textContaining('StateError'), findsNothing);
  });

  testWidgets(
    'AC4.3: Retry that throws a non-AppException shows the error view, not a spinner',
    (tester) async {
      final app = AppHarness(health: FakeHealthRepo());
      await app.pump(tester);
      app.health.calls.single.completeError(_networkError);
      await AppHarness.settle(tester);

      await tester.tap(_retry);
      await tester.pump();
      app.health.calls.last.completeError(StateError('boom'));
      await AppHarness.settle(tester);

      expect(find.byType(CircularProgressIndicator), findsNothing);
      expect(find.text(SplashScreen.errorTitle), findsOneWidget);
      expect(
        find.text('Something went wrong. Please try again.'),
        findsOneWidget,
      );
      expect(_retry, findsOneWidget);
    },
  );

  testWidgets('healthy + no stored token: goes to Login', (tester) async {
    final app = AppHarness();
    await app.pump(tester);

    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    expect(app.remote.getCurrentUserCalls, 0);
  });

  testWidgets('healthy + stored token + /me OK: goes to Home', (tester) async {
    final app = AppHarness(
      storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
    );
    await app.pump(tester);

    expect(find.text('Conversations'), findsOneWidget);
    expect(app.remote.getCurrentUserCalls, 1);
  });

  testWidgets('/me network error: error + Retry, tokens kept', (tester) async {
    final app = AppHarness(
      storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
    );
    app.remote.onGetCurrentUser = () async => throw _networkError;
    await app.pump(tester);

    expect(find.text(SplashScreen.errorTitle), findsOneWidget);
    expect(_retry, findsOneWidget);
    expect(app.storage.refreshToken, 'R1');
    expect(app.storage.clearCount, 0);

    app.remote.onGetCurrentUser = null; // back online
    await tester.tap(_retry);
    await AppHarness.settle(tester);
    expect(find.text('Conversations'), findsOneWidget);
  });

  testWidgets('/me 401 that survived the interceptor: goes to Login', (
    tester,
  ) async {
    final app = AppHarness(
      storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
    );
    app.remote.onGetCurrentUser = () async => throw const ServerException(
      message: 'Your session has ended. Please log in again.',
      statusCode: 401,
      code: 'TOKEN_INVALID',
    );
    await app.pump(tester);

    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
  });
}

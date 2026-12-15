import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/router/app_router.dart';
import 'package:voxa/core/router/app_routes.dart';
import 'package:voxa/presentation/providers/auth_state_notifier.dart';

import '../../helpers/app_harness.dart';
import '../../helpers/fakes.dart';

void main() {
  group('authRedirect table', () {
    final authenticated = Authenticated(testUser);
    const all = [
      AppRoutes.splash,
      AppRoutes.login,
      AppRoutes.register,
      AppRoutes.home,
    ];

    test('AuthUnknown: everything except / goes to /', () {
      expect(authRedirect(const AuthUnknown(), AppRoutes.splash), isNull);
      for (final at in all.skip(1)) {
        expect(authRedirect(const AuthUnknown(), at), AppRoutes.splash);
      }
    });

    test('Unauthenticated: / and /home go to /login', () {
      const state = Unauthenticated();
      expect(authRedirect(state, AppRoutes.splash), AppRoutes.login);
      expect(authRedirect(state, AppRoutes.home), AppRoutes.login);
      expect(authRedirect(state, AppRoutes.login), isNull);
      expect(authRedirect(state, AppRoutes.register), isNull);
    });

    test('Authenticated: /, /login and /register go to /home', () {
      expect(authRedirect(authenticated, AppRoutes.splash), AppRoutes.home);
      expect(authRedirect(authenticated, AppRoutes.login), AppRoutes.home);
      expect(authRedirect(authenticated, AppRoutes.register), AppRoutes.home);
      expect(authRedirect(authenticated, AppRoutes.home), isNull);
    });

    test('spec 012: until the splash releases, a known state waits on /', () {
      for (final state in [authenticated, const Unauthenticated()]) {
        expect(
          authRedirect(state, AppRoutes.splash, splashReleased: false),
          isNull,
        );
      }
      expect(
        authRedirect(authenticated, AppRoutes.splash, splashReleased: true),
        AppRoutes.home,
      );
      expect(
        authRedirect(
          const Unauthenticated(),
          AppRoutes.splash,
          splashReleased: true,
        ),
        AppRoutes.login,
      );
      expect(
        authRedirect(
          const AuthUnknown(),
          AppRoutes.splash,
          splashReleased: false,
        ),
        isNull,
      );
      // Every other location is unchanged by the gate.
      for (final released in [true, false]) {
        expect(
          authRedirect(
            const Unauthenticated(),
            AppRoutes.home,
            splashReleased: released,
          ),
          AppRoutes.login,
        );
        expect(
          authRedirect(
            authenticated,
            AppRoutes.login,
            splashReleased: released,
          ),
          AppRoutes.home,
        );
        expect(
          authRedirect(
            const AuthUnknown(),
            AppRoutes.home,
            splashReleased: released,
          ),
          AppRoutes.splash,
        );
      }
    });

    test('/chat/:id: signed in stays, signed out goes to /login', () {
      final chat = AppRoutes.chatPath('c 1/x');
      expect(chat, '/chat/c%201%2Fx');
      expect(authRedirect(authenticated, chat), isNull);
      expect(authRedirect(const Unauthenticated(), chat), AppRoutes.login);
      expect(authRedirect(const AuthUnknown(), chat), AppRoutes.splash);
    });

    test('spec 010: a chat without AI consent goes to the consent screen', () {
      final noConsent = Authenticated(testUserWithoutConsent);
      final chat = AppRoutes.chatPath('c1');
      expect(
        authRedirect(noConsent, chat),
        '${AppRoutes.aiConsent}?next=%2Fchat%2Fc1',
      );
      // The rest of the app works without consent.
      for (final at in [
        AppRoutes.home,
        AppRoutes.gallery,
        AppRoutes.profile,
        AppRoutes.aiConsent,
      ]) {
        expect(authRedirect(noConsent, at), isNull, reason: at);
      }
      expect(
        authRedirect(const Unauthenticated(), AppRoutes.aiConsent),
        AppRoutes.login,
      );
    });

    test('spec 011: Talk without AI consent goes to consent, then back', () {
      final noConsent = Authenticated(testUserWithoutConsent);
      final talk = AppRoutes.talkPath('c1');
      expect(talk, '/chat/c1/talk');
      expect(
        authRedirect(noConsent, talk),
        '${AppRoutes.aiConsent}?next=%2Fchat%2Fc1%2Ftalk',
      );
      expect(authRedirect(authenticated, talk), isNull);
      expect(authRedirect(const Unauthenticated(), talk), AppRoutes.login);
      // Only a chat or its Talk view is followed after consent.
      expect(safeConsentNext(talk), talk);
      expect(safeConsentNext(AppRoutes.chatPath('c1')), '/chat/c1');
      for (final next in [
        '/chat/c1/talk/x',
        '/chat/c1/other',
        'https://evil.test/chat/c1/talk',
        '/chat/c1/talk?x=1',
        null,
      ]) {
        expect(safeConsentNext(next), isNull, reason: next);
      }
    });
  });

  testWidgets('unauthenticated navigation to /home lands on Login', (
    tester,
  ) async {
    final app = AppHarness();
    await app.pump(tester);

    app.container.read(appRouterProvider).go(AppRoutes.home);
    await AppHarness.settle(tester);

    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    expect(find.textContaining('Hi,'), findsNothing);
  });

  testWidgets('authenticated navigation to /login lands on Home', (
    tester,
  ) async {
    final app = AppHarness(
      storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
    );
    await app.pump(tester);

    app.container.read(appRouterProvider).go(AppRoutes.login);
    await AppHarness.settle(tester);

    expect(find.text('Conversations'), findsOneWidget);
  });

  testWidgets('a session-ended event goes to Login with a one-time banner', (
    tester,
  ) async {
    final app = AppHarness(
      storage: InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1'),
    );
    await app.pump(tester);
    expect(find.text('Conversations'), findsOneWidget);

    app.container.read(sessionEventsProvider).emitSessionEnded();
    await AppHarness.settle(tester);

    expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
    expect(
      find.text('Your session has ended. Please log in again.'),
      findsOneWidget,
    );

    // Shown once: Register and back to Login, and it is gone.
    await tester.tap(find.text('Sign up'));
    await AppHarness.settle(tester);
    await tester.tap(find.widgetWithText(TextButton, 'Log in'));
    await AppHarness.settle(tester);
    expect(
      find.text('Your session has ended. Please log in again.'),
      findsNothing,
    );
  });
}

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/domain/models/auth_session.dart';
import 'package:voxa/presentation/screens/login_screen.dart';

import '../helpers/app_harness.dart';
import '../helpers/fakes.dart';
import '../helpers/widget_harness.dart';

Finder get _logInButton => find.widgetWithText(FilledButton, 'Log in');

Future<void> _enter(WidgetTester tester, String email, String password) async {
  await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Password'),
    password,
  );
}

Future<void> _tapLogIn(WidgetTester tester) async {
  await tester.tap(find.byType(FilledButton));
  await AppHarness.settle(tester);
}

void main() {
  late AppHarness app;

  // No stored session: the splash routes to Login.
  Future<void> pumpLogin(WidgetTester tester) async {
    app = AppHarness();
    await app.pump(tester);
    expect(_logInButton, findsOneWidget);
  }

  testWidgets('shows the Login form with the app name and the Sign up link', (
    tester,
  ) async {
    await pumpLogin(tester);

    expect(find.text('Voxa'), findsOneWidget);
    expect(find.text('Log in to your account'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Email'), findsOneWidget);
    expect(find.widgetWithText(TextFormField, 'Password'), findsOneWidget);
    expect(find.text('Sign up'), findsOneWidget);
  });

  testWidgets('email offers saved usernames to password managers', (
    tester,
  ) async {
    await pumpLogin(tester);

    final email = tester.widget<TextField>(
      find.descendant(
        of: find.widgetWithText(TextFormField, 'Email'),
        matching: find.byType(TextField),
      ),
    );
    expect(email.autofillHints, contains(AutofillHints.username));
    expect(email.autofillHints, contains(AutofillHints.email));
    expect(email.keyboardType, TextInputType.emailAddress);
    expect(email.autocorrect, isFalse);
  });

  testWidgets('empty submit shows inline errors and calls nothing', (
    tester,
  ) async {
    await pumpLogin(tester);

    await _tapLogIn(tester);

    expect(fieldError('Email', 'Enter your email'), findsOneWidget);
    expect(fieldError('Password', 'Enter your password'), findsOneWidget);
    expect(app.remote.loginCalls, isEmpty);
  });

  testWidgets('invalid email shows the format message', (tester) async {
    await pumpLogin(tester);

    await _enter(tester, 'omar@example', 'whatever');
    await _tapLogIn(tester);

    expect(fieldError('Email', 'Enter a valid email address'), findsOneWidget);
    expect(app.remote.loginCalls, isEmpty);
  });

  testWidgets('password show/hide toggle', (tester) async {
    await pumpLogin(tester);
    EditableText password() => tester.widget<EditableText>(
      find.descendant(
        of: find.widgetWithText(TextFormField, 'Password'),
        matching: find.byType(EditableText),
      ),
    );

    expect(password().obscureText, isTrue);
    await tester.tap(find.byTooltip('Show password'));
    await tester.pump();
    expect(password().obscureText, isFalse);
    await tester.tap(find.byTooltip('Hide password'));
    await tester.pump();
    expect(password().obscureText, isTrue);
  });

  testWidgets(
    'while pending: progress indicator, disabled button, no double submit',
    (tester) async {
      await pumpLogin(tester);
      final pending = Completer<AuthSession>();
      app.remote.onLogin = (_) => pending.future;

      await _enter(tester, 'omar@example.com', 's3cretpass');
      await tester.tap(_logInButton);
      await tester.pump();

      final button = tester.widget<FilledButton>(find.byType(FilledButton));
      expect(button.onPressed, isNull);
      expect(
        find.descendant(
          of: find.byType(FilledButton),
          matching: find.byType(CircularProgressIndicator),
        ),
        findsOneWidget,
      );
      await tester.tap(find.byType(FilledButton), warnIfMissed: false);
      await tester.pump();
      expect(app.remote.loginCalls, hasLength(1));

      pending.complete(FakeAuthRemoteDataSource.session());
      await AppHarness.settle(tester);
      expect(find.text('Conversations'), findsOneWidget);
    },
  );

  testWidgets('INVALID_CREDENTIALS shows a form banner, not a field error', (
    tester,
  ) async {
    await pumpLogin(tester);
    app.remote.onLogin = (_) async => throw const ServerException(
      message: 'Email or password is incorrect.',
      statusCode: 401,
      code: 'INVALID_CREDENTIALS',
    );

    await _enter(tester, 'omar@example.com', 'wrong-pass1');
    await _tapLogIn(tester);

    expect(find.text('Email or password is incorrect.'), findsOneWidget);
    expect(
      fieldError('Email', 'Email or password is incorrect.'),
      findsNothing,
    );
    expect(
      fieldError('Password', 'Email or password is incorrect.'),
      findsNothing,
    );
    expect(_logInButton, findsOneWidget);
    expect(app.storage.refreshToken, isNull);
  });

  testWidgets('network error shows the network message', (tester) async {
    await pumpLogin(tester);
    app.remote.onLogin = (_) async =>
        throw const NetworkException(message: ErrorInterceptor.networkMessage);

    await _enter(tester, 'omar@example.com', 's3cretpass');
    await _tapLogIn(tester);

    expect(find.text(ErrorInterceptor.networkMessage), findsOneWidget);
  });

  testWidgets('an unexpected error shows generic text, never raw text', (
    tester,
  ) async {
    await pumpLogin(tester);
    app.remote.onLogin = (_) async => throw StateError('internal detail');

    await _enter(tester, 'omar@example.com', 's3cretpass');
    await _tapLogIn(tester);

    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('internal detail'), findsNothing);
    expect(find.textContaining('StateError'), findsNothing);
  });

  testWidgets('success lands on Home and stores the session', (tester) async {
    await pumpLogin(tester);

    await _enter(tester, '  omar@example.com ', 's3cretpass');
    await _tapLogIn(tester);

    expect(find.text('Conversations'), findsOneWidget);
    expect(app.remote.loginCalls.single.email, 'omar@example.com');
    expect(app.remote.loginCalls.single.password, 's3cretpass');
    expect(app.storage.refreshToken, 'refresh-1');
  });

  testWidgets('the Sign up link opens Register and back', (tester) async {
    await pumpLogin(tester);

    await tester.tap(find.text('Sign up'));
    await AppHarness.settle(tester);
    expect(find.widgetWithText(FilledButton, 'Create account'), findsOneWidget);

    await tester.tap(find.widgetWithText(TextButton, 'Log in'));
    await AppHarness.settle(tester);
    expect(_logInButton, findsOneWidget);
  });

  group('throttled (spec 008 AC17)', () {
    for (final email in ['omar@example.com', 'nobody@example.com']) {
      testWidgets('RATE_LIMITED: the wait, submit disabled until then, same '
          'text for any email ($email)', (tester) async {
        await pumpLogin(tester);
        app.remote.onLogin = (_) async => throw const ServerException(
          message: 'Too many attempts. Try again later.',
          statusCode: 429,
          code: 'RATE_LIMITED',
          retryAfterSeconds: 900,
        );
        await _enter(tester, email, 's3cretpass');
        await _tapLogIn(tester);

        expect(
          find.text('Too many attempts. Try again in 15 minutes.'),
          findsOneWidget,
        );
        expect(tester.widget<FilledButton>(_logInButton).onPressed, isNull);
        expect(find.textContaining('!'), findsNothing);

        await tester.pump(const Duration(seconds: 901));
        expect(tester.widget<FilledButton>(_logInButton).onPressed, isNotNull);
      });
    }

    testWidgets('the wait counts down and the banner goes when it ends', (
      tester,
    ) async {
      await pumpLogin(tester);
      app.remote.onLogin = (_) async => throw const ServerException(
        message: 'Too many attempts. Try again later.',
        statusCode: 429,
        code: 'RATE_LIMITED',
        retryAfterSeconds: 180,
      );
      await _enter(tester, 'omar@example.com', 's3cretpass');
      await _tapLogIn(tester);
      expect(
        find.text('Too many attempts. Try again in 3 minutes.'),
        findsOneWidget,
      );

      for (var i = 0; i < 70; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(
        find.text('Too many attempts. Try again in 2 minutes.'),
        findsOneWidget,
      );
      expect(tester.widget<FilledButton>(_logInButton).onPressed, isNull);

      for (var i = 0; i < 111; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.textContaining('Too many attempts'), findsNothing);
      expect(tester.widget<FilledButton>(_logInButton).onPressed, isNotNull);
    });

    testWidgets('a throttle without a wait after an ended wait still shows '
        'its banner (008 code review)', (tester) async {
      await pumpLogin(tester);
      app.remote.onLogin = (_) async => throw const ServerException(
        message: 'Too many attempts. Try again later.',
        statusCode: 429,
        code: 'RATE_LIMITED',
        retryAfterSeconds: 2,
      );
      await _enter(tester, 'omar@example.com', 's3cretpass');
      await _tapLogIn(tester);
      for (var i = 0; i < 3; i++) {
        await tester.pump(const Duration(seconds: 1));
      }
      expect(find.textContaining('Too many attempts'), findsNothing);

      app.remote.onLogin = (_) async => throw const ServerException(
        message: 'Too many attempts. Try again later.',
        statusCode: 429,
        code: 'RATE_LIMITED',
      );
      await _tapLogIn(tester);
      expect(find.text('Too many attempts. Try again later.'), findsOneWidget);
    });

    testWidgets('a long email wraps at 320dp and 200% text instead of being '
        'cut off', (tester) async {
      useWindow(tester, const Size(320, 640));
      tester.platformDispatcher.textScaleFactorTestValue = 2.0;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await pumpLogin(tester);
      final field = find.byType(EditableText).first;
      await tester.enterText(find.byType(TextFormField).first, 'a@b.io');
      await tester.pump();
      final oneLine = tester.getSize(field).height;

      await tester.enterText(
        find.byType(TextFormField).first,
        'maya.chen.long.address@example.com',
      );
      await tester.pump();
      expect(tester.widget<EditableText>(field).maxLines, isNull);
      expect(tester.getSize(field).height, greaterThan(oneLine * 1.5));
      expect(tester.takeException(), isNull);
    });
  });

  // Stage 9: the submit is the shared AppButton; the form fits everywhere.
  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      testWidgets('fits at $size, text x$scale', (tester) async {
        useWindow(tester, size);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        await pumpLogin(tester);
        expect(tester.takeException(), isNull);
        expect(find.widgetWithText(FilledButton, 'Log in'), findsOneWidget);
        // "Sign up" is one button that wraps whole under the question, never
        // splitting into a lone "up" (009 carry-forward), centred.
        final signUp = find.widgetWithText(TextButton, LoginScreen.signUp);
        expect(signUp, findsOneWidget);
        final question = find.text(LoginScreen.noAccount);
        final sameLine =
            (tester.getCenter(signUp).dy - tester.getCenter(question).dy)
                .abs() <
            8;
        if (!sameLine) {
          expect(
            tester.getCenter(signUp).dy,
            greaterThan(tester.getBottomLeft(question).dy),
          );
        }
        expect(
          tester.getSize(find.text(LoginScreen.signUp)).height,
          lessThan(tester.getSize(signUp).height),
        );
      });
    }
  }
}

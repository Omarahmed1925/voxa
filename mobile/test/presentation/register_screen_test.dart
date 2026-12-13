import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/app_exception.dart';

import '../helpers/app_harness.dart';
import '../helpers/widget_harness.dart';

Future<void> _fill(
  WidgetTester tester, {
  String name = 'Omar',
  String email = 'omar@example.com',
  String password = 'abcdefg1',
}) async {
  await tester.enterText(find.widgetWithText(TextFormField, 'Name'), name);
  await tester.enterText(find.widgetWithText(TextFormField, 'Email'), email);
  await tester.enterText(
    find.widgetWithText(TextFormField, 'Password'),
    password,
  );
}

Future<void> _submit(WidgetTester tester) async {
  await tester.tap(find.byType(FilledButton));
  await AppHarness.settle(tester);
}

void main() {
  late AppHarness app;

  Future<void> pumpRegister(WidgetTester tester) async {
    app = AppHarness();
    await app.pump(tester);
    await tester.tap(find.text("Don't have an account? Sign up"));
    await AppHarness.settle(tester);
    expect(find.widgetWithText(FilledButton, 'Create account'), findsOneWidget);
  }

  testWidgets('same title pattern as Login: brand, then headline', (
    tester,
  ) async {
    await pumpRegister(tester);

    expect(find.text('Voxa'), findsOneWidget);
    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('password rules are shown before the first submit', (
    tester,
  ) async {
    await pumpRegister(tester);
    const hint = 'At least 8 characters, with a letter and a number';

    expect(fieldError('Password', hint), findsOneWidget);

    await _fill(tester, password: 'short1');
    await _submit(tester);

    // The validation error replaces the hint.
    expect(fieldError('Password', 'Use at least 8 characters'), findsOneWidget);
    expect(fieldError('Password', hint), findsNothing);
  });

  testWidgets('email and name use the shared field configuration', (
    tester,
  ) async {
    await pumpRegister(tester);

    TextField inner(String label) => tester.widget<TextField>(
      find.descendant(
        of: find.widgetWithText(TextFormField, label),
        matching: find.byType(TextField),
      ),
    );
    expect(inner('Email').autofillHints, [
      AutofillHints.email,
      AutofillHints.newUsername,
    ]);
    expect(inner('Email').keyboardType, TextInputType.emailAddress);
    expect(inner('Name').autofillHints, [AutofillHints.name]);
    expect(inner('Name').textCapitalization, TextCapitalization.words);
  });

  testWidgets('empty submit: every field required, nothing sent', (
    tester,
  ) async {
    await pumpRegister(tester);

    await _submit(tester);

    expect(fieldError('Name', 'Enter your name'), findsOneWidget);
    expect(fieldError('Email', 'Enter your email'), findsOneWidget);
    expect(fieldError('Password', 'Enter your password'), findsOneWidget);
    expect(app.remote.registerCalls, isEmpty);
  });

  for (final (password, message) in [
    ('abcdef1', 'Use at least 8 characters'),
    ('a1${'é' * 36}', 'Use at most 72 bytes - try a shorter password'),
    ('12345678', 'Include at least one letter'),
    ('abcdefgh', 'Include at least one number'),
  ]) {
    testWidgets('password rule: $message', (tester) async {
      await pumpRegister(tester);

      await _fill(tester, password: password);
      await _submit(tester);

      expect(fieldError('Password', message), findsOneWidget);
      expect(app.remote.registerCalls, isEmpty);
    });
  }

  for (final name in ['A', '  A  ', 'n' * 51]) {
    testWidgets('name rule: "$name"', (tester) async {
      await pumpRegister(tester);

      await _fill(tester, name: name);
      await _submit(tester);

      expect(
        fieldError('Name', 'Name must be 2-50 characters'),
        findsOneWidget,
      );
      expect(app.remote.registerCalls, isEmpty);
    });
  }

  testWidgets('EMAIL_TAKEN appears inline on Email, not as a banner', (
    tester,
  ) async {
    await pumpRegister(tester);
    app.remote.onRegister = (_) async => throw const ServerException(
      message: 'An account with this email already exists.',
      statusCode: 409,
      code: 'EMAIL_TAKEN',
    );

    await _fill(tester);
    await _submit(tester);

    expect(
      fieldError('Email', 'An account with this email already exists.'),
      findsOneWidget,
    );
    expect(
      find.text('An account with this email already exists.'),
      findsOneWidget,
    );

    // Changing the email clears it.
    await tester.enterText(
      find.widgetWithText(TextFormField, 'Email'),
      'other@example.com',
    );
    await AppHarness.settle(tester);
    expect(
      find.text('An account with this email already exists.'),
      findsNothing,
    );
  });

  testWidgets('other server errors show a form banner', (tester) async {
    await pumpRegister(tester);
    app.remote.onRegister = (_) async => throw const ServerException(
      message: 'Some details are not valid. Please check and try again.',
      statusCode: 400,
      code: 'VALIDATION_ERROR',
    );

    await _fill(tester);
    await _submit(tester);

    expect(
      find.text('Some details are not valid. Please check and try again.'),
      findsOneWidget,
    );
  });

  testWidgets('success lands on Home with the trimmed name sent', (
    tester,
  ) async {
    await pumpRegister(tester);

    await _fill(tester, name: '  Omar ', email: ' omar@example.com');
    await _submit(tester);

    expect(find.text('Conversations'), findsOneWidget);
    final sent = app.remote.registerCalls.single;
    expect(sent.displayName, 'Omar');
    expect(sent.email, 'omar@example.com');
    expect(sent.password, 'abcdefg1');
    expect(app.storage.refreshToken, 'refresh-1');
  });

  // Stage 9: the submit is the shared AppButton; the form fits everywhere.
  for (final size in overflowSizes) {
    for (final scale in overflowScales) {
      testWidgets('fits at $size, text x$scale', (tester) async {
        useWindow(tester, size);
        tester.platformDispatcher.textScaleFactorTestValue = scale;
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        app = AppHarness();
        await app.pump(tester);
        final signUp = find.text("Don't have an account? Sign up");
        await tester.ensureVisible(signUp);
        await tester.tap(signUp);
        await AppHarness.settle(tester);
        expect(tester.takeException(), isNull);
        final submit = find.widgetWithText(
          FilledButton,
          'Create account',
          skipOffstage: false,
        );
        await tester.ensureVisible(submit);
        await tester.pump();
        expect(submit, findsOneWidget);
        expect(tester.takeException(), isNull);
      });
    }
  }
}

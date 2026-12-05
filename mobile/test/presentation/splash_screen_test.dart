import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/app.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/backend_health.dart';
import 'package:voxa/domain/repositories/health_repo.dart';

/// Fake repository: each call returns a future the test completes explicitly,
/// so loading, success and error states can be observed one by one. No network.
class FakeHealthRepo implements HealthRepo {
  final List<Completer<BackendHealth>> calls = [];

  @override
  Future<BackendHealth> checkHealth() {
    final call = Completer<BackendHealth>();
    calls.add(call);
    return call.future;
  }
}

final _health = BackendHealth(
  status: 'UP',
  version: '0.1.0',
  time: DateTime.utc(2026, 12, 5, 21, 30),
);

const _networkError = NetworkException(
  message: "Can't reach the server. Check that the backend is running.",
);

void main() {
  late FakeHealthRepo fakeRepo;

  Future<void> pumpApp(WidgetTester tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [healthRepoProvider.overrideWithValue(fakeRepo)],
        child: const VoxaApp(),
      ),
    );
    await tester.pump();
  }

  setUp(() => fakeRepo = FakeHealthRepo());

  testWidgets('shows loading, then the success text with the backend version', (
    tester,
  ) async {
    await pumpApp(tester);

    expect(find.text('Voxa'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Connecting…'), findsOneWidget);

    fakeRepo.calls.single.complete(_health);
    await tester.pump();

    expect(find.text('Backend connected · v0.1.0'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('Voxa'), findsOneWidget);
  });

  testWidgets('shows a readable error message and a Retry button on failure', (
    tester,
  ) async {
    await pumpApp(tester);

    fakeRepo.calls.single.completeError(_networkError);
    await tester.pump();

    expect(find.text("Can't reach the backend"), findsOneWidget);
    expect(find.text(_networkError.message), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);
    expect(find.textContaining('Exception'), findsNothing);
    expect(find.text('Voxa'), findsOneWidget);
    // Auto-retry is disabled: the error stays until the user acts.
    await tester.pump(const Duration(seconds: 5));
    expect(fakeRepo.calls, hasLength(1));
    expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);
  });

  testWidgets('Retry shows loading, then success once the backend is back', (
    tester,
  ) async {
    await pumpApp(tester);
    fakeRepo.calls.single.completeError(_networkError);
    await tester.pump();
    expect(find.widgetWithText(FilledButton, 'Retry'), findsOneWidget);

    await tester.tap(find.widgetWithText(FilledButton, 'Retry'));
    await tester.pump();

    expect(fakeRepo.calls, hasLength(2));
    expect(find.byType(CircularProgressIndicator), findsOneWidget);
    expect(find.text('Connecting…'), findsOneWidget);
    expect(find.text("Can't reach the backend"), findsNothing);

    fakeRepo.calls.last.complete(_health);
    await tester.pump();

    expect(find.text('Backend connected · v0.1.0'), findsOneWidget);
    expect(find.widgetWithText(FilledButton, 'Retry'), findsNothing);
  });

  testWidgets('never shows raw text for errors that are not AppException', (
    tester,
  ) async {
    await pumpApp(tester);

    fakeRepo.calls.single.completeError(StateError('internal detail'));
    await tester.pump();

    expect(find.text("Can't reach the backend"), findsOneWidget);
    expect(
      find.text('Something went wrong. Please try again.'),
      findsOneWidget,
    );
    expect(find.textContaining('internal detail'), findsNothing);
    expect(find.textContaining('StateError'), findsNothing);
  });
}

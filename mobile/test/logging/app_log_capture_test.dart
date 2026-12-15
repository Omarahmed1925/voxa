import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/app.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/error/error_reporting.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/presentation/splash/launch_screen_gate.dart';
import 'package:voxa/presentation/splash/splash_timeline.dart';

import '../helpers/app_harness.dart';
import '../helpers/capture_errors.dart';
import '../helpers/fakes.dart';

/// Log follow-ups 3 and 5: the login and Home error paths, through the real
/// Dio stack (auth, error mapping, the debug logger) down to a stub HTTP
/// adapter, write no password, email, token or conversation title to any log
/// sink. The stub server is worst-case: its error messages echo user input.
const _password = 'Corr3ct-Horse-Battery';
const _wrongPassword = 'Wr0ng-Horse-Battery';
const _email = 'private.person@example.com';
const _access = 'eyJhbGciOiJIUzI1NiJ9.private-access.sig';
const _refresh = 'privateRefreshToken0123456789abcdefghijkl';
const _title = 'SENTINEL-TITLE-9f3';
const _secrets = [_password, _wrongPassword, _email, _access, _refresh, _title];

class _StubServer {
  int listCalls = 0;

  ResponseBody handle(RequestOptions options) {
    final path = options.path;
    if (path == ApiEndpoints.login) {
      final body = options.data as Map<String, dynamic>;
      if (body['password'] != _password) {
        return jsonResponse(
          401,
          errorJson('INVALID_CREDENTIALS', 'No account for $_email'),
        );
      }
      return jsonResponse(200, {
        'accessToken': _access,
        'refreshToken': _refresh,
        'user': {...userJson(), 'email': _email},
      });
    }
    if (path == ApiEndpoints.conversations) {
      if (listCalls++ == 0) {
        return jsonResponse(500, errorJson('INTERNAL_ERROR'));
      }
      return jsonResponse(200, {
        'items': [
          {
            'id': '6a1f0c4e-2b7d-4f3a-9c55-0e8d1b2a3c4d',
            'title': _title,
            'createdAt': '2026-12-06T10:00:00Z',
            'updatedAt': '2026-12-06T10:00:00Z',
          },
        ],
        'page': 0,
        'size': 20,
        'hasNext': false,
      });
    }
    if (options.method == 'PATCH') {
      return jsonResponse(
        400,
        errorJson('VALIDATION_ERROR', 'title "${options.data}" is invalid'),
      );
    }
    if (options.method == 'DELETE') {
      return jsonResponse(503, errorJson('UNAVAILABLE', 'down: $_title'));
    }
    return jsonResponse(404, errorJson('NOT_FOUND'));
  }
}

Future<void> _settle(WidgetTester tester) => AppHarness.settle(tester);

void main() {
  testWidgets('login and Home error paths log no credentials or titles', (
    tester,
  ) async {
    final server = _StubServer();
    final container = ProviderContainer(
      overrides: [
        healthRepoProvider.overrideWithValue(FakeHealthRepo(autoHealthy: true)),
        tokenStorageProvider.overrideWithValue(InMemoryTokenStorage()),
        clockProvider.overrideWithValue(() => testNow),
        launchScreenGoneProvider.overrideWithValue(() => null),
        refreshDioProvider.overrideWith(
          (ref) =>
              DioFactory.createRefreshClient(baseUrl: 'http://stub.test')
                ..httpClientAdapter = StubAdapter(server.handle),
        ),
        dioProvider.overrideWith(
          (ref) => DioFactory.create(
            baseUrl: 'http://stub.test',
            refreshClient: ref.watch(refreshDioProvider),
            tokenStorage: ref.watch(tokenStorageProvider),
            sessionEvents: ref.watch(sessionEventsProvider),
          )..httpClientAdapter = StubAdapter(server.handle),
        ),
      ],
    );
    addTearDown(container.dispose);

    final logs = await captureErrors(() async {
      await tester.pumpWidget(
        UncontrolledProviderScope(container: container, child: const VoxaApp()),
      );
      // Spec 012: the splash animation plays before the hand-off.
      await tester.pump(SplashTimeline.total);
      await _settle(tester);

      // Login: a wrong password, then the right one.
      final emailField = find.widgetWithText(TextFormField, 'Email');
      final passwordField = find.widgetWithText(TextFormField, 'Password');
      await tester.enterText(emailField, _email);
      await tester.enterText(passwordField, _wrongPassword);
      await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
      await _settle(tester);
      expect(find.text('Email or password is incorrect.'), findsOneWidget);
      await tester.enterText(passwordField, _password);
      await tester.tap(find.widgetWithText(FilledButton, 'Log in'));
      await _settle(tester);

      // Home: the first page fails (500), Retry loads the sentinel row.
      expect(find.text('Unable to load conversations'), findsOneWidget);
      await tester.tap(find.text('Retry'));
      await _settle(tester);
      expect(find.text(_title), findsOneWidget);

      // Rename rejected by the server (its message echoes the title).
      await tester.longPress(find.text(_title));
      await _settle(tester);
      await tester.enterText(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(TextField),
        ),
        '$_title v2',
      );
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(FilledButton),
        ),
      );
      await _settle(tester);
      await tester.tap(find.text('Cancel'));
      await _settle(tester);

      // Delete fails (503): the row comes back with an error toast.
      await tester.tap(find.byTooltip('More options'));
      await _settle(tester);
      await tester.tap(find.text('Delete').last);
      await _settle(tester);
      await tester.tap(
        find.descendant(
          of: find.byType(Dialog),
          matching: find.byType(FilledButton),
        ),
      );
      await _settle(tester);
      expect(find.text(_title), findsOneWidget);
    });

    // The paths really ran and were logged ...
    expect(logs.all, contains('*** DioException ***'));
    expect(
      logs.all,
      contains('ServerException(statusCode: 401, code: INVALID_CREDENTIALS)'),
    );
    expect(logs.all, contains('code: VALIDATION_ERROR'));
    expect(logs.all, contains('statusCode: 503'));
    // ... and no log line holds a credential, an email or a title.
    expectNoSecrets(logs.all, _secrets);
  });

  test('negative control: a logged title fails the same assertion', () async {
    final logs = await captureErrors(() async {
      debugPrint('Renamed to $_title');
    });

    expect(
      () => expectNoSecrets(logs.all, _secrets),
      throwsA(isA<TestFailure>()),
    );
  });

  group('production error handlers (ErrorReporting)', () {
    test('log type and code only, never the message', () async {
      final previousFlutter = FlutterError.onError;
      final previousPlatform = PlatformDispatcher.instance.onError;
      late CapturedLogs logs;
      try {
        logs = await captureErrors(() async {
          ErrorReporting.install();
          FlutterError.onError!(
            FlutterErrorDetails(
              exception: StateError('title was $_title for $_email'),
            ),
          );
          final handled = PlatformDispatcher.instance.onError!(
            const ServerException(
              message: 'No account for $_email',
              statusCode: 401,
              code: 'INVALID_CREDENTIALS',
            ),
            StackTrace.empty,
          );
          expect(handled, isTrue);
        });
      } finally {
        FlutterError.onError = previousFlutter;
        PlatformDispatcher.instance.onError = previousPlatform;
      }

      expect(logs.all, contains('Flutter error: StateError'));
      expect(
        logs.all,
        contains('Uncaught error: ServerException(401, INVALID_CREDENTIALS)'),
      );
      expectNoSecrets(logs.all, _secrets);
    });

    test('AppException strings carry no message (device log line)', () {
      const error = ServerException(
        message: 'No account for $_email',
        statusCode: 401,
        code: 'INVALID_CREDENTIALS',
      );
      expect(
        error.toString(),
        'ServerException(statusCode: 401, code: INVALID_CREDENTIALS)',
      );
      expect(
        const NetworkException(message: 'offline at $_email').toString(),
        isNot(contains(_email)),
      );
    });
  });
}

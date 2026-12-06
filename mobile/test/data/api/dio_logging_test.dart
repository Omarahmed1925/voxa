import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/auth/session_events.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/dto/login_request_dto.dart';

import '../../helpers/capture_errors.dart';
import '../../helpers/fakes.dart';

/// Log follow-ups 1 and 2: the production logger branch (no injected
/// `logPrint`; it prints through `debugPrint`) never shows credentials,
/// during a login, a silent refresh, a /me call and a failed login.
void main() {
  const password = 'Sup3r-Secret-Pass';
  const email = 'omar.private@example.com';
  const loginAccess = 'eyJhbGciOiJIUzI1NiJ9.login-access.sig';
  const loginRefresh = 'loginRefreshToken0123456789abcdefghijklmnop';
  const newAccess = 'eyJhbGciOiJIUzI1NiJ9.new-access.sig';
  const newRefresh = 'newRefreshToken0123456789abcdefghijklmnopqr';
  const secrets = [
    password,
    email,
    loginAccess,
    loginRefresh,
    newAccess,
    newRefresh,
    'password',
    'accessToken',
    'refreshToken',
  ];

  (Dio, InMemoryTokenStorage) clients() {
    final storage = InMemoryTokenStorage();
    final refreshClient =
        DioFactory.createRefreshClient(baseUrl: 'http://backend.test')
          ..httpClientAdapter = StubAdapter(
            (_) => jsonResponse(
              200,
              authJson(accessToken: newAccess, refreshToken: newRefresh),
            ),
          );
    final dio =
        DioFactory.create(
            baseUrl: 'http://backend.test',
            refreshClient: refreshClient,
            tokenStorage: storage,
            sessionEvents: SessionEvents(),
          )
          ..httpClientAdapter = StubAdapter((options) {
            if (options.path == ApiEndpoints.login) {
              final body = options.data as Map<String, dynamic>;
              return body['password'] == password
                  ? jsonResponse(
                      200,
                      authJson(
                        accessToken: loginAccess,
                        refreshToken: loginRefresh,
                      ),
                    )
                  : jsonResponse(
                      401,
                      errorJson('INVALID_CREDENTIALS', 'Email $email is wrong'),
                    );
            }
            return options.headers['Authorization'] == 'Bearer $newAccess'
                ? jsonResponse(200, userJson())
                : jsonResponse(401, errorJson('TOKEN_EXPIRED'));
          });
    return (dio, storage);
  }

  test(
    'debug logs contain no password, email, tokens, Bearer or body keys',
    () async {
      final (dio, storage) = clients();
      final webServices = WebServices(dio: dio);

      final logs = await captureErrors(() async {
        await expectLater(
          webServices.login(
            const LoginRequestDto(email: email, password: 'wrong-pass-1'),
          ),
          throwsA(isA<DioException>()),
        );
        final login = await webServices.login(
          const LoginRequestDto(email: email, password: password),
        );
        await storage.saveTokens(
          accessToken: login.accessToken!,
          refreshToken: login.refreshToken!,
        );
        await webServices.getMe(); // 401 TOKEN_EXPIRED -> refresh -> replay
      });

      expect(storage.accessToken, newAccess, reason: 'the refresh happened');
      expect(logs.all, contains('*** Request ***'), reason: 'logging is on');
      // Follow-up 2: the device line of a failed login is status + code only.
      expect(
        logs.all,
        contains('ServerException(statusCode: 401, code: INVALID_CREDENTIALS)'),
      );
      expect(logs.all, isNot(contains('is wrong')));
      expectNoSecrets(logs.all, secrets);
    },
  );

  test(
    'negative control: a logger that prints bodies and headers is caught',
    () async {
      final (dio, storage) = clients();
      await storage.saveTokens(
        accessToken: newAccess,
        refreshToken: newRefresh,
      );
      dio.interceptors.add(
        LogInterceptor(
          requestBody: true,
          requestHeader: true,
          logPrint: (o) => debugPrint(o.toString()),
        ),
      );

      final logs = await captureErrors(() async {
        await WebServices(dio: dio)
            .login(const LoginRequestDto(email: email, password: password));
        await WebServices(dio: dio).getMe();
      });

      expect(logs.all, contains(password));
      expect(logs.all, contains('Bearer $newAccess'));
      expect(
        () => expectNoSecrets(logs.all, secrets),
        throwsA(isA<TestFailure>()),
      );
    },
  );

  test(
    'both clients use the same base options; only the main one refreshes',
    () {
      final refreshClient = DioFactory.createRefreshClient(
        baseUrl: 'http://backend.test',
      );
      final dio = DioFactory.create(
        baseUrl: 'http://backend.test',
        refreshClient: refreshClient,
        tokenStorage: InMemoryTokenStorage(),
        sessionEvents: SessionEvents(),
      );

      expect(refreshClient.options.baseUrl, dio.options.baseUrl);
      expect(refreshClient.options.receiveTimeout, dio.options.receiveTimeout);
      expect(
        dio.interceptors.map((i) => i.runtimeType.toString()),
        containsAllInOrder([
          'AuthInterceptor',
          'ErrorInterceptor',
          'LogInterceptor',
        ]),
      );
      expect(
        refreshClient.interceptors.map((i) => i.runtimeType.toString()),
        isNot(contains('AuthInterceptor')),
      );
      final loggers = [
        ...dio.interceptors,
        ...refreshClient.interceptors,
      ].whereType<LogInterceptor>();
      for (final logger in loggers) {
        expect(logger.requestBody, isFalse);
        expect(logger.responseBody, isFalse);
        expect(logger.requestHeader, isFalse);
        expect(logger.responseHeader, isFalse);
      }
    },
  );
}

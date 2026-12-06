import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/auth/session_events.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/dto/login_request_dto.dart';

import '../../helpers/fakes.dart';

/// AC4.1: debug logging of the main and the refresh client never contains
/// credentials, during a login, a silent refresh and a /me call.
void main() {
  test('debug logs contain no password, tokens, Bearer or body keys', () async {
    const password = 'Sup3r-Secret-Pass';
    const loginAccess = 'eyJhbGciOiJIUzI1NiJ9.login-access.sig';
    const loginRefresh = 'loginRefreshToken0123456789abcdefghijklmnop';
    const newAccess = 'eyJhbGciOiJIUzI1NiJ9.new-access.sig';
    const newRefresh = 'newRefreshToken0123456789abcdefghijklmnopqr';

    final logs = <String>[];
    final storage = InMemoryTokenStorage();
    final refreshClient =
        DioFactory.createRefreshClient(
            baseUrl: 'http://backend.test',
            logPrint: (o) => logs.add(o.toString()),
          )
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
            logPrint: (o) => logs.add(o.toString()),
          )
          ..httpClientAdapter = StubAdapter((options) {
            if (options.path == ApiEndpoints.login) {
              return jsonResponse(
                200,
                authJson(accessToken: loginAccess, refreshToken: loginRefresh),
              );
            }
            return options.headers['Authorization'] == 'Bearer $newAccess'
                ? jsonResponse(200, userJson())
                : jsonResponse(401, errorJson('TOKEN_EXPIRED'));
          });
    final webServices = WebServices(dio: dio);

    final login = await webServices.login(
      const LoginRequestDto(email: 'omar@example.com', password: password),
    );
    await storage.saveTokens(
      accessToken: login.accessToken!,
      refreshToken: login.refreshToken!,
    );
    await webServices.getMe(); // 401 TOKEN_EXPIRED -> refresh -> replay

    expect(storage.accessToken, newAccess, reason: 'the refresh happened');
    final output = logs.join('\n');
    expect(output, contains('*** Request ***'), reason: 'logging is on');
    for (final secret in [
      password,
      loginAccess,
      loginRefresh,
      newAccess,
      newRefresh,
      'Bearer',
      'password',
      'accessToken',
      'refreshToken',
      'eyJ',
    ]) {
      expect(output, isNot(contains(secret)), reason: secret);
    }
  });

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

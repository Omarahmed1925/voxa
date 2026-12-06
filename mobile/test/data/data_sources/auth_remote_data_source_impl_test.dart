import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/auth_remote_data_source_impl.dart';
import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/domain/models/register_request.dart';

import '../../helpers/fakes.dart';

(AuthRemoteDataSourceImpl, StubAdapter) _dataSource(
  ResponseBody Function(RequestOptions) handler,
) {
  final adapter = StubAdapter(handler);
  final dio = Dio(BaseOptions(baseUrl: 'http://backend.test'))
    ..httpClientAdapter = adapter
    ..interceptors.add(ErrorInterceptor());
  return (
    AuthRemoteDataSourceImpl(webServices: WebServices(dio: dio)),
    adapter,
  );
}

void main() {
  test('login sends exact keys and maps AuthResponse to a session', () async {
    final (dataSource, adapter) = _dataSource(
      (_) => jsonResponse(200, authJson(accessToken: 'A1', refreshToken: 'R1')),
    );

    final session = await dataSource.login(
      const LoginRequest(email: ' omar@example.com ', password: ' pass word1 '),
    );

    final request = adapter.requests.single;
    expect(request.path, ApiEndpoints.login);
    expect(request.method, 'POST');
    expect(request.data, {
      'email': 'omar@example.com',
      'password': ' pass word1 ',
    });
    expect(session.accessToken, 'A1');
    expect(session.refreshToken, 'R1');
    expect(session.user.id, testUser.id);
    expect(session.user.displayName, 'Omar');
    expect(session.user.createdAt, DateTime.utc(2026, 12, 6, 10));
  });

  test('register sends email, password and displayName', () async {
    final (dataSource, adapter) = _dataSource(
      (_) => jsonResponse(201, authJson(accessToken: 'A1', refreshToken: 'R1')),
    );

    await dataSource.register(
      const RegisterRequest(
        email: 'omar@example.com ',
        password: 'abcdefg1',
        displayName: ' Omar ',
      ),
    );

    expect(adapter.requests.single.path, ApiEndpoints.register);
    expect(adapter.requests.single.data, {
      'email': 'omar@example.com',
      'password': 'abcdefg1',
      'displayName': 'Omar',
    });
  });

  test(
    'logout posts the refresh token without an Authorization header',
    () async {
      final (dataSource, adapter) = _dataSource(
        (_) => ResponseBody.fromString('', 204),
      );

      await dataSource.logout('R1');

      expect(adapter.requests.single.path, ApiEndpoints.logout);
      expect(adapter.requests.single.data, {'refreshToken': 'R1'});
      expect(authorizationOf(adapter.requests.single), isNull);
    },
  );

  test('getCurrentUser maps /me and marks it as requiring auth', () async {
    final (dataSource, adapter) = _dataSource(
      (_) => jsonResponse(200, userJson()),
    );

    final user = await dataSource.getCurrentUser();

    expect(user.email, 'omar@example.com');
    expect(adapter.requests.single.path, ApiEndpoints.me);
    expect(adapter.requests.single.extra['requiresAuth'], isTrue);
  });

  test('missing tokens become ServerException.invalidResponse', () async {
    final (dataSource, _) = _dataSource(
      (_) => jsonResponse(200, {'accessToken': 'A1', 'user': userJson()}),
    );

    await expectLater(
      dataSource.login(const LoginRequest(email: 'a@b.co', password: 'x')),
      throwsA(
        isA<ServerException>().having(
          (e) => e.message,
          'message',
          const ServerException.invalidResponse().message,
        ),
      ),
    );
  });

  test(
    'a user missing fields becomes ServerException.invalidResponse',
    () async {
      final (dataSource, _) = _dataSource(
        (_) => jsonResponse(200, {'id': 'x', 'email': 'a@b.co'}),
      );

      await expectLater(
        dataSource.getCurrentUser(),
        throwsA(isA<ServerException>()),
      );
    },
  );

  test('409 EMAIL_TAKEN arrives as ServerException with the code', () async {
    final (dataSource, _) = _dataSource(
      (_) => jsonResponse(409, errorJson('EMAIL_TAKEN')),
    );

    await expectLater(
      dataSource.register(
        const RegisterRequest(
          email: 'a@b.co',
          password: 'abcdefg1',
          displayName: 'Al',
        ),
      ),
      throwsA(
        isA<ServerException>().having((e) => e.code, 'code', 'EMAIL_TAKEN'),
      ),
    );
  });
}

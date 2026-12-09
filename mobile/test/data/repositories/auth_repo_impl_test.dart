import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/repositories/auth_repo_impl.dart';
import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/domain/models/register_request.dart';

import '../../helpers/fakes.dart';

void main() {
  late FakeAuthRemoteDataSource remote;
  late InMemoryTokenStorage storage;
  late AuthRepoImpl repo;

  setUp(() {
    remote = FakeAuthRemoteDataSource();
    storage = InMemoryTokenStorage();
    repo = AuthRepoImpl(remoteDataSource: remote, tokenStorage: storage);
  });

  test('login stores the token pair and returns only the user', () async {
    final user = await repo.login(
      const LoginRequest(email: 'omar@example.com', password: 'x'),
    );

    expect(user.displayName, 'Omar');
    expect(storage.accessToken, 'access-1');
    expect(storage.refreshToken, 'refresh-1');
  });

  test('register stores the token pair', () async {
    await repo.register(
      const RegisterRequest(
        email: 'a@b.co',
        password: 'abcdefg1',
        displayName: 'Al',
      ),
    );

    expect(storage.refreshToken, 'refresh-1');
  });

  test('a failed login stores nothing', () async {
    remote.onLogin = (_) async => throw const ServerException(
      message: 'Email or password is incorrect.',
      statusCode: 401,
      code: 'INVALID_CREDENTIALS',
    );

    await expectLater(
      repo.login(const LoginRequest(email: 'a@b.co', password: 'x')),
      throwsA(isA<ServerException>()),
    );
    expect(storage.refreshToken, isNull);
  });

  test('logout revokes the stored refresh token and clears storage', () async {
    storage
      ..accessToken = 'A1'
      ..refreshToken = 'R1';

    await repo.logout();

    expect(remote.logoutCalls, ['R1']);
    expect(storage.refreshToken, isNull);
    expect(storage.accessToken, isNull);
  });

  test('logout clears storage even when the server is unreachable', () async {
    storage.refreshToken = 'R1';
    remote.onLogout = (_) async =>
        throw const NetworkException(message: 'offline');

    await repo.logout();

    expect(storage.refreshToken, isNull);
  });

  test('logout without a stored session does not call the server', () async {
    await repo.logout();

    expect(remote.logoutCalls, isEmpty);
  });

  test('hasStoredSession follows the refresh token', () async {
    expect(await repo.hasStoredSession(), isFalse);
    storage.refreshToken = 'R1';
    expect(await repo.hasStoredSession(), isTrue);
  });

  group('deleteAccount', () {
    setUp(() {
      storage
        ..accessToken = 'A1'
        ..refreshToken = 'R1';
    });

    test(
      'success: the server deleted it, then the tokens are cleared',
      () async {
        await repo.deleteAccount('pw-1');
        expect(remote.deleteAccountCalls, ['pw-1']);
        expect(storage.accessToken, isNull);
        expect(storage.refreshToken, isNull);
      },
    );

    for (final (name, error) in [
      (
        'wrong password',
        const ServerException(
          message: 'The password is incorrect.',
          statusCode: 403,
          code: 'PASSWORD_INCORRECT',
        ),
      ),
      (
        'throttled',
        const ServerException(
          message: 'Too many attempts. Try again later.',
          statusCode: 429,
          code: 'RATE_LIMITED',
          retryAfterSeconds: 600,
        ),
      ),
      ('offline', const NetworkException(message: 'offline')),
    ]) {
      test('$name: the error passes through and the session is kept', () async {
        remote.onDeleteAccount = (_) async => throw error;
        await expectLater(repo.deleteAccount('pw-1'), throwsA(same(error)));
        expect(storage.accessToken, 'A1');
        expect(storage.refreshToken, 'R1');
      });
    }
  });
}

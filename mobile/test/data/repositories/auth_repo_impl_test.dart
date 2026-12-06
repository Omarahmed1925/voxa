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
}

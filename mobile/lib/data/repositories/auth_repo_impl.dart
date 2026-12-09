import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/storage/token_storage.dart';
import 'package:voxa/data/data_sources/auth_remote_data_source.dart';
import 'package:voxa/domain/models/auth_session.dart';
import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/domain/models/register_request.dart';
import 'package:voxa/domain/models/user.dart';
import 'package:voxa/domain/repositories/auth_repo.dart';

/// Coordinates the auth API with token storage. Tokens stop here: callers only
/// get the [User].
class AuthRepoImpl implements AuthRepo {
  final AuthRemoteDataSource remoteDataSource;
  final TokenStorage tokenStorage;

  AuthRepoImpl({required this.remoteDataSource, required this.tokenStorage});

  @override
  Future<User> register(RegisterRequest request) async =>
      _store(await remoteDataSource.register(request));

  @override
  Future<User> login(LoginRequest request) async =>
      _store(await remoteDataSource.login(request));

  @override
  Future<void> logout() async {
    try {
      final refreshToken = await tokenStorage.readRefreshToken();
      if (refreshToken != null) {
        await remoteDataSource.logout(refreshToken);
      }
    } on AppException {
      // Best effort: offline or a server error must not keep the user logged
      // in. The token expires server-side on its own (30 days).
    } finally {
      await tokenStorage.clear();
    }
  }

  @override
  Future<User> getCurrentUser() => remoteDataSource.getCurrentUser();

  @override
  Future<bool> hasStoredSession() async =>
      await tokenStorage.readRefreshToken() != null;

  @override
  Future<void> deleteAccount(String password) async {
    await remoteDataSource.deleteAccount(password);
    // The tokens are dead server-side already; only now forget them.
    await tokenStorage.clear();
  }

  Future<User> _store(AuthSession session) async {
    await tokenStorage.saveTokens(
      accessToken: session.accessToken,
      refreshToken: session.refreshToken,
    );
    return session.user;
  }
}

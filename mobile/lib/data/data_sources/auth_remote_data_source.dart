import 'package:voxa/domain/models/auth_session.dart';
import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/domain/models/register_request.dart';
import 'package:voxa/domain/models/user.dart';

abstract class AuthRemoteDataSource {
  Future<AuthSession> register(RegisterRequest request);

  Future<AuthSession> login(LoginRequest request);

  /// Revokes [refreshToken] on the server.
  Future<void> logout(String refreshToken);

  Future<User> getCurrentUser();

  /// `DELETE /me`: deletes the account and all its data.
  Future<void> deleteAccount(String password);
}

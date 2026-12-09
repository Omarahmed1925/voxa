import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/domain/models/register_request.dart';
import 'package:voxa/domain/models/user.dart';

abstract class AuthRepo {
  /// Creates the account and stores the new session.
  Future<User> register(RegisterRequest request);

  /// Logs in and stores the new session.
  Future<User> login(LoginRequest request);

  /// Ends the session on the server when reachable, and always locally.
  Future<void> logout();

  /// The user of the stored session (`GET /me`).
  Future<User> getCurrentUser();

  /// Whether a session is stored on this device.
  Future<bool> hasStoredSession();

  /// Deletes the account on the server (`DELETE /me`), then forgets the
  /// stored session. On any failure the session is kept.
  Future<void> deleteAccount(String password);
}

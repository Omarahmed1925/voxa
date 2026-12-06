/// Where the access/refresh token pair lives. Only the auth interceptor and the
/// auth repository use it; no other class reads or passes tokens around.
abstract class TokenStorage {
  Future<String?> readAccessToken();

  /// A stored refresh token means there is a session to restore.
  Future<String?> readRefreshToken();

  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  });

  Future<void> clear();
}

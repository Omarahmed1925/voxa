import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:voxa/core/storage/token_storage.dart';

/// Keychain (iOS) / Keystore-backed (Android) token storage. Tokens never go to
/// shared preferences or plain files.
class SecureTokenStorage implements TokenStorage {
  static const String accessTokenKey = 'voxa.accessToken';
  static const String refreshTokenKey = 'voxa.refreshToken';

  /// iOS: readable after the first unlock (background refresh works) and never
  /// migrated to another device. Android: the package's default
  /// `AndroidOptions()` (RSA-OAEP key wrapping + AES-GCM), which its README
  /// recommends for most apps.
  static const FlutterSecureStorage defaultStorage = FlutterSecureStorage(
    iOptions: IOSOptions(
      accessibility: KeychainAccessibility.first_unlock_this_device,
    ),
    aOptions: AndroidOptions(),
  );

  final FlutterSecureStorage _storage;

  const SecureTokenStorage({this._storage = defaultStorage});

  @override
  Future<String?> readAccessToken() => _read(accessTokenKey);

  @override
  Future<String?> readRefreshToken() => _read(refreshTokenKey);

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    await _storage.write(key: accessTokenKey, value: accessToken);
    await _storage.write(key: refreshTokenKey, value: refreshToken);
  }

  @override
  Future<void> clear() async {
    await _storage.delete(key: accessTokenKey);
    await _storage.delete(key: refreshTokenKey);
  }

  /// A read can fail when the platform keys are gone (for example after a
  /// backup restore to a new device). That is treated as "no session": the
  /// unreadable entries are removed and the user logs in again, instead of the
  /// splash crashing.
  Future<String?> _read(String key) async {
    try {
      return await _storage.read(key: key);
    } on Object {
      try {
        await clear();
      } on Object {
        // Nothing more to do; the next successful write replaces the entries.
      }
      return null;
    }
  }
}

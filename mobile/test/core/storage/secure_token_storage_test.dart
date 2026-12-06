import 'package:flutter/services.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/storage/secure_token_storage.dart';

/// Reads fail as they do when Keystore keys are lost after a backup restore.
class _UnreadableStorage extends FlutterSecureStorage {
  const _UnreadableStorage();

  @override
  Future<String?> read({
    required String key,
    AppleOptions? iOptions,
    AndroidOptions? aOptions,
    LinuxOptions? lOptions,
    WebOptions? webOptions,
    AppleOptions? mOptions,
    WindowsOptions? wOptions,
  }) => Future.error(PlatformException(code: 'Failed to unwrap key'));
}

void main() {
  setUp(() => FlutterSecureStorage.setMockInitialValues({}));

  test('saves, reads and clears both tokens', () async {
    const storage = SecureTokenStorage();

    expect(await storage.readRefreshToken(), isNull);
    await storage.saveTokens(accessToken: 'A1', refreshToken: 'R1');
    expect(await storage.readAccessToken(), 'A1');
    expect(await storage.readRefreshToken(), 'R1');

    await storage.clear();
    expect(await storage.readAccessToken(), isNull);
    expect(await storage.readRefreshToken(), isNull);
  });

  test('uses the documented keys', () async {
    FlutterSecureStorage.setMockInitialValues({
      'voxa.accessToken': 'A0',
      'voxa.refreshToken': 'R0',
    });
    const storage = SecureTokenStorage();

    expect(await storage.readAccessToken(), 'A0');
    expect(await storage.readRefreshToken(), 'R0');
  });

  test('a failing read clears storage and means "no session"', () async {
    FlutterSecureStorage.setMockInitialValues({'voxa.refreshToken': 'R0'});
    const storage = SecureTokenStorage(storage: _UnreadableStorage());

    expect(await storage.readRefreshToken(), isNull);
    expect(await storage.readAccessToken(), isNull);
    // The unreadable entry was deleted from the underlying store.
    expect(
      await const FlutterSecureStorage().read(key: 'voxa.refreshToken'),
      isNull,
    );
  });
}

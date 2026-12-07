import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/storage/cached_token_storage.dart';

import '../../helpers/fakes.dart';

/// Counts every call into the "secure" storage.
class _CountingStorage extends InMemoryTokenStorage {
  _CountingStorage({super.accessToken, super.refreshToken});

  int reads = 0;
  int writes = 0;
  bool failWrites = false;

  @override
  Future<String?> readAccessToken() {
    reads++;
    return super.readAccessToken();
  }

  @override
  Future<String?> readRefreshToken() {
    reads++;
    return super.readRefreshToken();
  }

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    writes++;
    if (failWrites) throw StateError('keystore unavailable');
    await super.saveTokens(
      accessToken: accessToken,
      refreshToken: refreshToken,
    );
  }
}

void main() {
  test('a second read does not hit the secure storage', () async {
    final inner = _CountingStorage(accessToken: 'A1', refreshToken: 'R1');
    final cached = CachedTokenStorage(inner);

    expect(await cached.readAccessToken(), 'A1');
    expect(await cached.readAccessToken(), 'A1');
    expect(await cached.readRefreshToken(), 'R1');
    expect(await cached.readRefreshToken(), 'R1');

    expect(inner.reads, 2); // one cold read per token
  });

  test('"no token" is cached too', () async {
    final inner = _CountingStorage();
    final cached = CachedTokenStorage(inner);

    expect(await cached.readAccessToken(), isNull);
    expect(await cached.readAccessToken(), isNull);
    expect(inner.reads, 1);
  });

  test('save writes through and serves the new tokens from memory', () async {
    final inner = _CountingStorage(accessToken: 'A1', refreshToken: 'R1');
    final cached = CachedTokenStorage(inner);
    await cached.readAccessToken();

    await cached.saveTokens(accessToken: 'A2', refreshToken: 'R2');

    expect(inner.accessToken, 'A2');
    expect(inner.refreshToken, 'R2');
    expect(await cached.readAccessToken(), 'A2');
    expect(await cached.readRefreshToken(), 'R2');
    expect(inner.reads, 1);
  });

  test(
    'clear writes through and reads as empty without a platform read',
    () async {
      final inner = _CountingStorage(accessToken: 'A1', refreshToken: 'R1');
      final cached = CachedTokenStorage(inner);

      await cached.clear();

      expect(inner.clearCount, 1);
      expect(inner.accessToken, isNull);
      expect(await cached.readAccessToken(), isNull);
      expect(await cached.readRefreshToken(), isNull);
      expect(inner.reads, 0);
    },
  );

  test(
    'a failed save drops the cache, so the next read asks the device',
    () async {
      final inner = _CountingStorage(accessToken: 'A1', refreshToken: 'R1')
        ..failWrites = true;
      final cached = CachedTokenStorage(inner);
      await cached.readAccessToken();

      await expectLater(
        cached.saveTokens(accessToken: 'A2', refreshToken: 'R2'),
        throwsStateError,
      );

      expect(await cached.readAccessToken(), 'A1');
      expect(inner.reads, 2);
    },
  );

  test('toString has no token', () {
    final cached = CachedTokenStorage(_CountingStorage(accessToken: 'A1'));
    expect(cached.toString(), isNot(contains('A1')));
  });
}

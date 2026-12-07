import 'package:voxa/core/storage/token_storage.dart';

/// Keeps the tokens in memory in front of [TokenStorage] (normally the secure
/// storage), because every authenticated request reads the access token.
///
/// - A read hits the inner storage only while the cache is cold (once per
///   token per app run, or after a failed read).
/// - [saveTokens] and [clear] write through: the inner storage first, then the
///   cache, so the cache never holds a value the device does not have.
/// - Nothing is logged; [toString] has no token.
class CachedTokenStorage implements TokenStorage {
  CachedTokenStorage(this._inner);

  final TokenStorage _inner;

  _Cached? _access;
  _Cached? _refresh;

  @override
  Future<String?> readAccessToken() async =>
      (_access ??= _Cached(await _inner.readAccessToken())).value;

  @override
  Future<String?> readRefreshToken() async =>
      (_refresh ??= _Cached(await _inner.readRefreshToken())).value;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    try {
      await _inner.saveTokens(
        accessToken: accessToken,
        refreshToken: refreshToken,
      );
    } on Object {
      // Unknown what was written: read the device again next time.
      _access = _refresh = null;
      rethrow;
    }
    _access = _Cached(accessToken);
    _refresh = _Cached(refreshToken);
  }

  @override
  Future<void> clear() async {
    // Forget first: even if the platform delete fails, this app run no longer
    // sends the old tokens.
    _access = const _Cached(null);
    _refresh = const _Cached(null);
    await _inner.clear();
  }

  @override
  String toString() => 'CachedTokenStorage';
}

/// A cached read, including a cached "no token" (`null`).
class _Cached {
  const _Cached(this.value);

  final String? value;
}

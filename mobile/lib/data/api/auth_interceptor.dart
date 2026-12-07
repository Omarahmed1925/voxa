import 'package:dio/dio.dart';
import 'package:voxa/core/auth/session_events.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/storage/token_storage.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/dto/refresh_token_request_dto.dart';

/// Attaches the access token to protected requests and silently refreshes it.
///
/// - Only requests with `extra[requiresAuth] == true` get `Authorization`.
/// - A 401 `TOKEN_EXPIRED` on such a request triggers **one** shared refresh
///   (single flight), then the request is replayed once (`extra[retried]`).
/// - A rejected refresh (401/400), or any other 401 code for the token that is
///   still stored, clears the tokens and emits one "session ended" event. A
///   401 for an older token (a refresh or re-login happened meanwhile) is
///   replayed once with the current token and never ends the new session. A refresh that fails in transit keeps the
///   tokens: being offline must not log the user out.
/// - `/api/v1/auth/*` requests never trigger a refresh.
/// - Non-idempotent requests marked [sameSessionReplayOnly] (chat POST) are
///   replayed after a stale 401 only when this interceptor refreshed the
///   token they were sent with (the same session). After a logout / login
///   (possibly another account) the error passes through: no replay, and the
///   new session is not ended (003 carry-forward, security LOW 1).
///
/// The refresh goes through [_refreshServices], whose Dio has no
/// [AuthInterceptor], so refreshing can never recurse. Nothing here logs.
class AuthInterceptor extends Interceptor {
  static const String requiresAuth = 'requiresAuth';
  static const String retried = 'retried';
  static const String sameSessionReplayOnly = 'sameSessionReplayOnly';

  /// Old access token -> the token a refresh by this interceptor replaced it
  /// with. Following the chain from a sent token reaching the stored token
  /// proves the same session. Bounded; cleared when the session ends.
  final Map<String, String> _refreshedTo = {};
  static const int _refreshedToMax = 8;

  bool _sameSession(String? sent, String stored) {
    var token = sent;
    for (var i = 0; token != null && i <= _refreshedToMax; i++) {
      if (token == stored) return true;
      token = _refreshedTo[token];
    }
    return false;
  }

  static const String _bearerPrefix = 'Bearer ';

  final Dio _dio;
  final WebServices _refreshServices;
  final TokenStorage _tokenStorage;
  final SessionEvents _sessionEvents;

  Future<_RefreshOutcome>? _refreshInFlight;

  /// [dio] is the main client this interceptor is attached to (used to replay);
  /// [refreshServices] must wrap a separate Dio without this interceptor.
  AuthInterceptor({
    required this._dio,
    required this._refreshServices,
    required this._tokenStorage,
    required this._sessionEvents,
  });

  @override
  Future<void> onRequest(
    RequestOptions options,
    RequestInterceptorHandler handler,
  ) async {
    if (options.extra[requiresAuth] == true) {
      final accessToken = await _tokenStorage.readAccessToken();
      if (accessToken != null) {
        options.headers['Authorization'] = '$_bearerPrefix$accessToken';
      }
    }
    handler.next(options);
  }

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    if (!_mayRefresh(err)) {
      handler.next(err);
      return;
    }
    // A refresh or a new login may have finished after this request was
    // sent: the 401 (expired *or* invalid) is about an old token, so it must
    // not end the new session. Replay once with the current token instead.
    final storedAccessToken = await _tokenStorage.readAccessToken();
    final sentAccessToken = _sentAccessToken(err.requestOptions);
    if (storedAccessToken != null && storedAccessToken != sentAccessToken) {
      if (err.requestOptions.extra[sameSessionReplayOnly] == true &&
          !_sameSession(sentAccessToken, storedAccessToken)) {
        handler.next(err);
        return;
      }
      await _replay(err, storedAccessToken, handler);
      return;
    }

    final code = ErrorInterceptor.errorCode(err.response?.data);
    if (code != ApiErrorCodes.tokenExpired) {
      // TOKEN_INVALID, UNAUTHORIZED, ... for the token we still hold:
      // refreshing cannot help.
      await _endSession();
      handler.next(err);
      return;
    }

    switch (await _refreshOnce()) {
      case _Refreshed(:final accessToken):
        await _replay(err, accessToken, handler);
      case _Rejected():
        handler.next(err);
      case _FailedInTransit(:final error):
        // Report the transport problem (NetworkException), not the 401.
        handler.next(error.copyWith(requestOptions: err.requestOptions));
    }
  }

  bool _mayRefresh(DioException err) {
    final options = err.requestOptions;
    return err.response?.statusCode == 401 &&
        options.extra[requiresAuth] == true &&
        options.extra[retried] != true &&
        !options.path.contains(ApiEndpoints.authPrefix);
  }

  /// All concurrent callers share one refresh; it is forgotten once it settles.
  Future<_RefreshOutcome> _refreshOnce() {
    return _refreshInFlight ??= _refresh().whenComplete(
      () => _refreshInFlight = null,
    );
  }

  Future<_RefreshOutcome> _refresh() async {
    final refreshToken = await _tokenStorage.readRefreshToken();
    if (refreshToken == null) {
      await _endSession();
      return const _Rejected();
    }
    final replacedAccessToken = await _tokenStorage.readAccessToken();
    try {
      final dto = await _refreshServices.refresh(
        RefreshTokenRequestDto(refreshToken: refreshToken),
      );
      final accessToken = dto.accessToken;
      final newRefreshToken = dto.refreshToken;
      if (accessToken == null || newRefreshToken == null) {
        // The old refresh token is already rotated server-side; keeping it
        // would only trigger reuse detection later.
        await _endSession();
        return const _Rejected();
      }
      await _tokenStorage.saveTokens(
        accessToken: accessToken,
        refreshToken: newRefreshToken,
      );
      if (replacedAccessToken != null) {
        _refreshedTo[replacedAccessToken] = accessToken;
        if (_refreshedTo.length > _refreshedToMax) {
          _refreshedTo.remove(_refreshedTo.keys.first);
        }
      }
      return _Refreshed(accessToken);
    } on DioException catch (e) {
      final status = e.response?.statusCode;
      if (status == 401 || status == 400) {
        await _endSession();
        return const _Rejected();
      }
      return _FailedInTransit(e);
    } on Object {
      // Unusable refresh response body (ServerException.invalidResponse).
      await _endSession();
      return const _Rejected();
    }
  }

  Future<void> _replay(
    DioException err,
    String accessToken,
    ErrorInterceptorHandler handler,
  ) async {
    final options = err.requestOptions.copyWith(
      headers: {
        ...err.requestOptions.headers,
        'Authorization': '$_bearerPrefix$accessToken',
      },
      extra: {...err.requestOptions.extra, retried: true},
    );
    try {
      handler.resolve(await _dio.fetch<Object?>(options));
    } on DioException catch (replayError) {
      handler.next(replayError);
    }
  }

  /// Clears the tokens; signals "session ended" only if there was a session,
  /// so late 401s after a logout do not produce extra events.
  Future<void> _endSession() async {
    _refreshedTo.clear();
    final hadSession = await _tokenStorage.readRefreshToken() != null;
    await _tokenStorage.clear();
    if (hadSession) _sessionEvents.emitSessionEnded();
  }

  static String? _sentAccessToken(RequestOptions options) {
    final header = options.headers['Authorization'];
    if (header is String && header.startsWith(_bearerPrefix)) {
      return header.substring(_bearerPrefix.length);
    }
    return null;
  }
}

sealed class _RefreshOutcome {
  const _RefreshOutcome();
}

class _Refreshed extends _RefreshOutcome {
  final String accessToken;

  const _Refreshed(this.accessToken);
}

/// The backend refused the refresh token; the session is over.
class _Rejected extends _RefreshOutcome {
  const _Rejected();
}

/// Timeout, no connection or a server error: tokens are kept.
class _FailedInTransit extends _RefreshOutcome {
  final DioException error;

  const _FailedInTransit(this.error);
}

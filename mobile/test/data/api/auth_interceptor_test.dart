import 'dart:async';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/auth/session_events.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/auth_interceptor.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/dto/login_request_dto.dart';

import '../../helpers/fakes.dart';

/// Real Dio clients from [DioFactory] (auth -> error -> logger), with stub
/// adapters for the main and the refresh client. No network.
class _Harness {
  _Harness({
    required FutureOr<ResponseBody> Function(RequestOptions) main,
    required FutureOr<ResponseBody> Function(RequestOptions) refresh,
    String? accessToken = 'A1',
    String? refreshToken = 'R1',
  }) : storage = InMemoryTokenStorage(
         accessToken: accessToken,
         refreshToken: refreshToken,
       ) {
    mainAdapter = StubAdapter(main);
    refreshAdapter = StubAdapter(refresh);
    final refreshClient = DioFactory.createRefreshClient(
      baseUrl: 'http://backend.test',
      logPrint: logs.add,
    )..httpClientAdapter = refreshAdapter;
    dio = DioFactory.create(
      baseUrl: 'http://backend.test',
      refreshClient: refreshClient,
      tokenStorage: storage,
      sessionEvents: events,
      logPrint: logs.add,
    )..httpClientAdapter = mainAdapter;
    events.sessionEnded.listen((_) => sessionEndedCount++);
  }

  final InMemoryTokenStorage storage;
  final SessionEvents events = SessionEvents();
  final List<Object> logs = [];
  late final StubAdapter mainAdapter;
  late final StubAdapter refreshAdapter;
  late final Dio dio;
  int sessionEndedCount = 0;

  Future<Response<Object?>> getMe() => dio.get<Object?>(
    ApiEndpoints.me,
    options: Options(extra: {AuthInterceptor.requiresAuth: true}),
  );

  Future<Response<Object?>> postChat() => dio.post<Object?>(
    ApiEndpoints.chat('c1'),
    data: {'content': 'x'},
    options: Options(
      extra: {
        AuthInterceptor.requiresAuth: true,
        AuthInterceptor.sameSessionReplayOnly: true,
      },
    ),
  );

  int get refreshCalls => refreshAdapter.requests.length;
}

ResponseBody _tokenExpired() => jsonResponse(401, errorJson('TOKEN_EXPIRED'));

ResponseBody _meFor(RequestOptions options, String validToken) =>
    authorizationOf(options) == 'Bearer $validToken'
    ? jsonResponse(200, userJson())
    : _tokenExpired();

ResponseBody _refreshed(String access, String refresh) =>
    jsonResponse(200, authJson(accessToken: access, refreshToken: refresh));

/// Lets queued microtasks and stub futures run until [condition] holds.
Future<void> _until(bool Function() condition) async {
  for (var i = 0; i < 200 && !condition(); i++) {
    await Future<void>.delayed(Duration.zero);
  }
  expect(condition(), isTrue, reason: 'condition not reached');
}

AppException _appExceptionOf(Object error) =>
    (error as DioException).error! as AppException;

void main() {
  test(
    'attaches the access token only to requests marked requiresAuth',
    () async {
      final h = _Harness(
        main: (options) => options.path == ApiEndpoints.me
            ? jsonResponse(200, userJson())
            : jsonResponse(200, {
                'status': 'UP',
                'version': '0.1.0',
                'time': '2026-12-06T10:00:00Z',
              }),
        refresh: (_) => throw StateError('no refresh expected'),
      );

      await WebServices(dio: h.dio).getHealth();
      await WebServices(dio: h.dio).getMe();

      expect(authorizationOf(h.mainAdapter.requests[0]), isNull);
      expect(authorizationOf(h.mainAdapter.requests[1]), 'Bearer A1');
    },
  );

  test('public auth endpoints never get an Authorization header', () async {
    final h = _Harness(
      main: (_) =>
          jsonResponse(200, authJson(accessToken: 'A9', refreshToken: 'R9')),
      refresh: (_) => throw StateError('no refresh expected'),
    );

    await WebServices(dio: h.dio)
        .login(const LoginRequestDto(email: 'omar@example.com', password: 'x'));

    expect(authorizationOf(h.mainAdapter.requests.single), isNull);
  });

  test(
    'TOKEN_EXPIRED: refreshes once, saves the pair, replays, caller gets 200',
    () async {
      final h = _Harness(
        main: (options) => _meFor(options, 'A2'),
        refresh: (_) => _refreshed('A2', 'R2'),
      );

      final response = await h.getMe();

      expect(response.statusCode, 200);
      expect(h.refreshCalls, 1);
      expect(h.refreshAdapter.requests.single.data, {'refreshToken': 'R1'});
      expect(authorizationOf(h.refreshAdapter.requests.single), isNull);
      expect(h.storage.accessToken, 'A2');
      expect(h.storage.refreshToken, 'R2');
      expect(h.mainAdapter.requests, hasLength(2));
      final replay = h.mainAdapter.requests.last;
      expect(authorizationOf(replay), 'Bearer A2');
      expect(replay.extra[AuthInterceptor.retried], isTrue);
      expect(h.sessionEndedCount, 0);
    },
  );

  test(
    '3 concurrent TOKEN_EXPIRED failures share exactly one refresh',
    () async {
      final refreshGate = Completer<ResponseBody>();
      final h = _Harness(
        main: (options) => _meFor(options, 'A2'),
        refresh: (_) => refreshGate.future,
      );

      final calls = [h.getMe(), h.getMe(), h.getMe()];
      await _until(
        () => h.refreshCalls == 1 && h.mainAdapter.requests.length == 3,
      );
      // Give the other two 401s time to queue behind the in-flight refresh.
      for (var i = 0; i < 20; i++) {
        await Future<void>.delayed(Duration.zero);
      }
      expect(h.refreshCalls, 1);

      refreshGate.complete(_refreshed('A2', 'R2'));
      final responses = await Future.wait(calls);

      expect(responses.map((r) => r.statusCode), [200, 200, 200]);
      expect(h.refreshCalls, 1);
      final replays = h.mainAdapter.requests.skip(3);
      expect(replays.map(authorizationOf), everyElement('Bearer A2'));
      expect(h.storage.refreshToken, 'R2');
    },
  );

  test('a late 401 sent with a token older than the stored one is replayed without refreshing', () async {
    late _Harness h;
    h = _Harness(
      main: (options) {
        if (authorizationOf(options) == 'Bearer A1') {
          // Another request's refresh finishes while this one is in flight.
          h.storage.accessToken = 'A2';
          h.storage.refreshToken = 'R2';
          return _tokenExpired();
        }
        return jsonResponse(200, userJson());
      },
      refresh: (_) => throw StateError('no refresh expected'),
    );

    final response = await h.getMe();

    expect(response.statusCode, 200);
    expect(h.refreshCalls, 0);
    expect(authorizationOf(h.mainAdapter.requests.last), 'Bearer A2');
  });

  test(
    'a replayed request that fails with 401 again is not refreshed again',
    () async {
      final h = _Harness(
        main: (_) => _tokenExpired(),
        refresh: (_) => _refreshed('A2', 'R2'),
      );

      final error = await h.getMe().then<Object>(
        (_) => 'no error',
        onError: (Object e) => e,
      );

      expect(h.refreshCalls, 1);
      expect(h.mainAdapter.requests, hasLength(2));
      expect(
        _appExceptionOf(error),
        isA<ServerException>().having((e) => e.code, 'code', 'TOKEN_EXPIRED'),
      );
    },
  );

  test('refresh rejected: tokens cleared, ONE session event for 3 waiters, callers get ServerException', () async {
    final refreshGate = Completer<ResponseBody>();
    final h = _Harness(
      main: (_) => _tokenExpired(),
      refresh: (_) => refreshGate.future,
    );

    final calls = [
      for (var i = 0; i < 3; i++)
        h.getMe().then<Object>((_) => 'no error', onError: (Object e) => e),
    ];
    await _until(
      () => h.refreshCalls == 1 && h.mainAdapter.requests.length == 3,
    );
    for (var i = 0; i < 20; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    refreshGate.complete(jsonResponse(401, errorJson('TOKEN_INVALID')));
    final errors = await Future.wait(calls);
    await Future<void>.delayed(Duration.zero);

    expect(h.refreshCalls, 1);
    expect(h.storage.accessToken, isNull);
    expect(h.storage.refreshToken, isNull);
    expect(h.sessionEndedCount, 1);
    for (final error in errors) {
      expect(
        _appExceptionOf(error),
        isA<ServerException>().having((e) => e.statusCode, 'status', 401),
      );
    }
  });

  test('refresh answered with 400 is also a rejection', () async {
    final h = _Harness(
      main: (_) => _tokenExpired(),
      refresh: (_) => jsonResponse(400, errorJson('VALIDATION_ERROR')),
    );

    await h.getMe().then<Object>((_) => 'no error', onError: (Object e) => e);
    await Future<void>.delayed(Duration.zero);

    expect(h.storage.refreshToken, isNull);
    expect(h.sessionEndedCount, 1);
  });

  test('TOKEN_INVALID on a protected call: no refresh, tokens cleared, session event', () async {
    final h = _Harness(
      main: (_) => jsonResponse(401, errorJson('TOKEN_INVALID')),
      refresh: (_) => throw StateError('no refresh expected'),
    );

    final error = await h.getMe().then<Object>(
      (_) => 'no error',
      onError: (Object e) => e,
    );
    await Future<void>.delayed(Duration.zero);

    expect(h.refreshCalls, 0);
    expect(h.storage.accessToken, isNull);
    expect(h.storage.refreshToken, isNull);
    expect(h.sessionEndedCount, 1);
    expect(
      _appExceptionOf(error),
      isA<ServerException>().having((e) => e.code, 'code', 'TOKEN_INVALID'),
    );
  });

  test('a late TOKEN_INVALID for an old token after re-login leaves the new session intact', () async {
    late _Harness h;
    h = _Harness(
      main: (options) {
        if (authorizationOf(options) == 'Bearer A1') {
          // The user logged out and in again while this request was in
          // flight; the server now rejects the revoked old session's token.
          h.storage.accessToken = 'A9';
          h.storage.refreshToken = 'R9';
          return jsonResponse(401, errorJson('TOKEN_INVALID'));
        }
        return jsonResponse(200, userJson());
      },
      refresh: (_) => throw StateError('no refresh expected'),
    );

    final response = await h.getMe();
    await Future<void>.delayed(Duration.zero);

    expect(response.statusCode, 200);
    expect(authorizationOf(h.mainAdapter.requests.last), 'Bearer A9');
    expect(h.storage.accessToken, 'A9');
    expect(h.storage.refreshToken, 'R9');
    expect(h.sessionEndedCount, 0);
    expect(h.refreshCalls, 0);
  });

  test('a late TOKEN_INVALID for an old token after a refresh is not a logout, even if the replay fails', () async {
    late _Harness h;
    h = _Harness(
      main: (options) {
        if (authorizationOf(options) == 'Bearer A1') {
          h.storage.accessToken = 'A2';
          h.storage.refreshToken = 'R2';
        }
        return jsonResponse(401, errorJson('TOKEN_INVALID'));
      },
      refresh: (_) => throw StateError('no refresh expected'),
    );

    final error = await h.getMe().then<Object>(
      (_) => 'no error',
      onError: (Object e) => e,
    );
    await Future<void>.delayed(Duration.zero);

    // The replay (with A2) failed too, but it is marked retried, so it does
    // not loop; the first, stale 401 never cleared the new tokens.
    expect(h.mainAdapter.requests, hasLength(2));
    expect(_appExceptionOf(error), isA<ServerException>());
    expect(h.storage.refreshToken, 'R2');
  });

  test('401 on /auth/login: no refresh, tokens untouched', () async {
    final h = _Harness(
      main: (_) => jsonResponse(401, errorJson('INVALID_CREDENTIALS')),
      refresh: (_) => throw StateError('no refresh expected'),
    );

    final error = await WebServices(dio: h.dio)
        .login(const LoginRequestDto(email: 'omar@example.com', password: 'x'))
        .then<Object>((_) => 'no error', onError: (Object e) => e);

    expect(h.refreshCalls, 0);
    expect(h.storage.clearCount, 0);
    expect(h.storage.refreshToken, 'R1');
    expect(h.sessionEndedCount, 0);
    expect(
      _appExceptionOf(error),
      isA<ServerException>().having(
        (e) => e.code,
        'code',
        'INVALID_CREDENTIALS',
      ),
    );
  });

  test(
    'never refreshes for /auth/* paths, even if marked requiresAuth',
    () async {
      final h = _Harness(
        main: (_) => _tokenExpired(),
        refresh: (_) => throw StateError('no refresh expected'),
      );

      await h.dio
          .post<Object?>(
            ApiEndpoints.logout,
            options: Options(extra: {AuthInterceptor.requiresAuth: true}),
          )
          .then<Object>((_) => 'no error', onError: (Object e) => e);

      expect(h.refreshCalls, 0);
      expect(h.storage.clearCount, 0);
    },
  );

  test(
    'refresh connection error: tokens kept, no session event, NetworkException',
    () async {
      final h = _Harness(
        main: (_) => _tokenExpired(),
        refresh: (options) => throw DioException.connectionError(
          requestOptions: options,
          reason: 'Connection refused',
        ),
      );

      final error = await h.getMe().then<Object>(
        (_) => 'no error',
        onError: (Object e) => e,
      );
      await Future<void>.delayed(Duration.zero);

      expect(h.refreshCalls, 1);
      expect(h.storage.accessToken, 'A1');
      expect(h.storage.refreshToken, 'R1');
      expect(h.storage.clearCount, 0);
      expect(h.sessionEndedCount, 0);
      expect(_appExceptionOf(error), isA<NetworkException>());
      expect((error as DioException).requestOptions.path, ApiEndpoints.me);
    },
  );

  test('refresh timeout also keeps the tokens', () async {
    final h = _Harness(
      main: (_) => _tokenExpired(),
      refresh: (options) => throw DioException.receiveTimeout(
        timeout: const Duration(seconds: 20),
        requestOptions: options,
      ),
    );

    final error = await h.getMe().then<Object>(
      (_) => 'no error',
      onError: (Object e) => e,
    );

    expect(h.storage.refreshToken, 'R1');
    expect(h.sessionEndedCount, 0);
    expect(_appExceptionOf(error), isA<NetworkException>());
  });

  test(
    'a stale chat POST after logout/login is not replayed on the other account',
    () async {
      late _Harness h;
      h = _Harness(
        main: (options) {
          if (authorizationOf(options) == 'Bearer A1') {
            h.storage.accessToken = 'B1';
            h.storage.refreshToken = 'RB1';
            return jsonResponse(401, errorJson('TOKEN_INVALID'));
          }
          return jsonResponse(201, userJson());
        },
        refresh: (_) => throw StateError('no refresh expected'),
      );

      Object? error;
      try {
        await h.postChat();
      } on Object catch (e) {
        error = e;
      }
      await Future<void>.delayed(Duration.zero);

      expect(error, isA<DioException>());
      expect(h.mainAdapter.requests, hasLength(1), reason: 'no replay as B');
      expect(h.storage.accessToken, 'B1');
      expect(h.sessionEndedCount, 0);
    },
  );

  test(
    'a stale chat POST is replayed after a refresh of the same session',
    () async {
      late _Harness h;
      var first = true;
      h = _Harness(
        main: (options) {
          if (options.method == 'GET') return _meFor(options, 'A2');
          if (first) {
            first = false;
            return jsonResponse(401, errorJson('TOKEN_EXPIRED'));
          }
          return authorizationOf(options) == 'Bearer A2'
              ? jsonResponse(201, userJson())
              : jsonResponse(401, errorJson('TOKEN_EXPIRED'));
        },
        refresh: (_) => _refreshed('A2', 'R2'),
      );

      final response = await h.postChat();

      expect(response.statusCode, 201);
      expect(authorizationOf(h.mainAdapter.requests.last), 'Bearer A2');
      expect(h.sessionEndedCount, 0);
    },
  );
}

import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/health_remote_data_source_impl.dart';

/// Answers every request with a canned response (or throws), instead of the network.
class StubAdapter implements HttpClientAdapter {
  StubAdapter.respond(this.body, this.statusCode, {this.json = true})
    : failure = null;

  StubAdapter.fail(this.failure) : body = '', statusCode = 0, json = false;

  final String body;
  final int statusCode;
  final bool json;
  final DioException Function(RequestOptions options)? failure;

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    final failure = this.failure;
    if (failure != null) throw failure(options);
    return ResponseBody.fromString(
      body,
      statusCode,
      headers: {
        Headers.contentTypeHeader: [
          json ? Headers.jsonContentType : 'text/plain',
        ],
      },
    );
  }

  @override
  void close({bool force = false}) {}
}

HealthRemoteDataSourceImpl _dataSourceWith(HttpClientAdapter adapter) {
  final dio = Dio(BaseOptions(baseUrl: 'http://backend.test'))
    ..httpClientAdapter = adapter
    ..interceptors.add(ErrorInterceptor());
  return HealthRemoteDataSourceImpl(webServices: WebServices(dio: dio));
}

void main() {
  test('maps a valid health body to BackendHealth', () async {
    final dataSource = _dataSourceWith(
      StubAdapter.respond(
        jsonEncode({
          'status': 'UP',
          'version': '0.1.0',
          'time': '2026-12-05T21:30:00.123Z',
        }),
        200,
      ),
    );

    final health = await dataSource.checkHealth();

    expect(health.status, 'UP');
    expect(health.version, '0.1.0');
    expect(health.time, DateTime.utc(2026, 12, 5, 21, 30, 0, 123));
  });

  test('a body missing required fields becomes ServerException', () async {
    final dataSource = _dataSourceWith(
      StubAdapter.respond(jsonEncode({'status': 'UP'}), 200),
    );

    await expectLater(
      dataSource.checkHealth(),
      throwsA(
        isA<ServerException>().having(
          (e) => e.message,
          'message',
          const ServerException.invalidResponse().message,
        ),
      ),
    );
  });

  test('a non-object JSON body becomes ServerException', () async {
    final dataSource = _dataSourceWith(StubAdapter.respond('[1, 2]', 200));

    await expectLater(
      dataSource.checkHealth(),
      throwsA(isA<ServerException>()),
    );
  });

  test('a backend error body keeps its message and status code', () async {
    final dataSource = _dataSourceWith(
      StubAdapter.respond(
        jsonEncode({
          'code': 'NOT_FOUND',
          'message': 'Resource not found.',
          'timestamp': '2026-12-05T21:30:00Z',
        }),
        404,
      ),
    );

    await expectLater(
      dataSource.checkHealth(),
      throwsA(
        isA<ServerException>()
            .having((e) => e.message, 'message', 'Resource not found.')
            .having((e) => e.statusCode, 'statusCode', 404),
      ),
    );
  });

  test('an error without a JSON message falls back to generic text', () async {
    final dataSource = _dataSourceWith(
      StubAdapter.respond('<html>Bad Gateway</html>', 502, json: false),
    );

    await expectLater(
      dataSource.checkHealth(),
      throwsA(
        isA<ServerException>()
            .having(
              (e) => e.message,
              'message',
              ErrorInterceptor.genericServerMessage,
            )
            .having((e) => e.statusCode, 'statusCode', 502),
      ),
    );
  });

  test('a refused connection becomes NetworkException', () async {
    final dataSource = _dataSourceWith(
      StubAdapter.fail(
        (options) => DioException.connectionError(
          requestOptions: options,
          reason: 'Connection refused',
        ),
      ),
    );

    await expectLater(
      dataSource.checkHealth(),
      throwsA(
        isA<NetworkException>().having(
          (e) => e.message,
          'message',
          ErrorInterceptor.networkMessage,
        ),
      ),
    );
  });

  test('a timeout becomes NetworkException', () async {
    final dataSource = _dataSourceWith(
      StubAdapter.fail(
        (options) => DioException.receiveTimeout(
          timeout: const Duration(seconds: 20),
          requestOptions: options,
        ),
      ),
    );

    await expectLater(
      dataSource.checkHealth(),
      throwsA(isA<NetworkException>()),
    );
  });
}

import 'dart:io';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/error_interceptor.dart';

DioException _badResponse(int status, Object? data) {
  final options = RequestOptions(path: '/api/v1/x');
  return DioException.badResponse(
    statusCode: status,
    requestOptions: options,
    response: Response(requestOptions: options, statusCode: status, data: data),
  );
}

void main() {
  test('parses the backend code into ServerException.code', () {
    final e = ErrorInterceptor.map(
      _badResponse(409, {'code': 'EMAIL_TAKEN', 'message': 'server text'}),
    );

    expect(
      e,
      isA<ServerException>()
          .having((e) => e.code, 'code', 'EMAIL_TAKEN')
          .having((e) => e.statusCode, 'status', 409)
          .having(
            (e) => e.message,
            'message',
            'An account with this email already exists.',
          ),
    );
  });

  for (final (code, message) in [
    ('INVALID_CREDENTIALS', 'Email or password is incorrect.'),
    (
      'VALIDATION_ERROR',
      'Some details are not valid. Please check and try again.',
    ),
    ('TOKEN_EXPIRED', 'Your session has ended. Please log in again.'),
    ('TOKEN_INVALID', 'Your session has ended. Please log in again.'),
    ('UNAUTHORIZED', 'Your session has ended. Please log in again.'),
  ]) {
    test('friendly message for $code', () {
      expect(
        ErrorInterceptor.map(_badResponse(401, {'code': code, 'message': 'x'}))
            .message,
        message,
      );
    });
  }

  test('unknown code falls back to the backend message', () {
    final e = ErrorInterceptor.map(
      _badResponse(404, {
        'code': 'NOT_FOUND',
        'message': 'Resource not found.',
      }),
    );

    expect((e as ServerException).code, 'NOT_FOUND');
    expect(e.message, 'Resource not found.');
  });

  test('no JSON body: generic text and no code', () {
    final e = ErrorInterceptor.map(
      _badResponse(502, '<html>Bad Gateway</html>'),
    );

    expect((e as ServerException).code, isNull);
    expect(e.message, ErrorInterceptor.genericServerMessage);
  });

  group('unknown causes are logged by type only (round 2)', () {
    late List<String> lines;
    late DebugPrintCallback original;

    setUp(() {
      lines = [];
      original = debugPrint;
      debugPrint = (message, {wrapWidth}) => lines.add(message ?? '');
    });
    tearDown(() => debugPrint = original);

    for (final type in [DioExceptionType.unknown, DioExceptionType.cancel]) {
      test('${type.name}: generic text, cause type logged, no content', () {
        const secret = 'SENTINEL-socket-detail-7f';
        final e = ErrorInterceptor.map(
          DioException(
            requestOptions: RequestOptions(path: '/api/v1/x'),
            type: type,
            error: const SocketException(secret),
            message: secret,
          ),
        );

        expect(e, isA<UnexpectedException>());
        expect(e.message, ErrorInterceptor.unexpectedMessage);
        expect(lines, hasLength(1));
        expect(lines.single, contains('dio ${type.name}'));
        expect(lines.single, contains('SocketException'));
        expect(lines.join(), isNot(contains(secret)));
      });
    }

    test('a known cause logs nothing', () {
      ErrorInterceptor.map(
        DioException.connectionTimeout(
          timeout: const Duration(seconds: 1),
          requestOptions: RequestOptions(path: '/api/v1/x'),
        ),
      );
      expect(lines, isEmpty);
    });
  });
}

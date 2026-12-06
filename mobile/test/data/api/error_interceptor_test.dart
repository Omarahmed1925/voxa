import 'package:dio/dio.dart';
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
}

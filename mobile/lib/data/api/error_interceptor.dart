import 'package:dio/dio.dart';
import 'package:voxa/core/error/app_exception.dart';

/// Converts every [DioException] into an [AppException] carried in
/// [DioException.error], so data sources translate errors in one place.
class ErrorInterceptor extends Interceptor {
  static const String networkMessage =
      "Can't reach the server. Check that the backend is running.";
  static const String timeoutMessage =
      'The server took too long to respond. Please try again.';
  static const String genericServerMessage =
      'The server could not complete the request.';
  static const String unexpectedMessage =
      'Something went wrong. Please try again.';

  @override
  void onError(DioException err, ErrorInterceptorHandler handler) {
    handler.next(err.copyWith(error: map(err)));
  }

  static AppException map(DioException err) {
    switch (err.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.sendTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.transformTimeout:
        return const NetworkException(message: timeoutMessage);
      case DioExceptionType.connectionError:
      case DioExceptionType.badCertificate:
        return const NetworkException(message: networkMessage);
      case DioExceptionType.badResponse:
        final statusCode = err.response?.statusCode;
        return ServerException(
          message: _backendMessage(err.response?.data) ?? genericServerMessage,
          statusCode: statusCode,
        );
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        return const UnexpectedException(message: unexpectedMessage);
    }
  }

  /// Reads `message` from the backend error body `{code, message, timestamp}`.
  static String? _backendMessage(Object? data) {
    if (data is Map) {
      final message = data['message'];
      if (message is String && message.trim().isNotEmpty) {
        return message;
      }
    }
    return null;
  }
}

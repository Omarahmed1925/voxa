import 'package:dio/dio.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/error/error_reporting.dart';

/// Converts every [DioException] into an [AppException] carried in
/// [DioException.error], so data sources translate errors in one place.
class ErrorInterceptor extends Interceptor {
  static const String networkMessage =
      "Can't connect. Check your internet connection and try again.";
  static const String timeoutMessage =
      'The server took too long to respond. Please try again.';
  static const String genericServerMessage =
      'The server could not complete the request.';
  static const String unexpectedMessage = ApiErrorCodes.genericMessage;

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
        final data = err.response?.data;
        final code = errorCode(data);
        return ServerException(
          // The app's own text for known codes; otherwise the backend's message
          // (always written server-side, never exception text); otherwise generic.
          message:
              ApiErrorCodes.friendlyMessage(code) ??
              _backendMessage(data) ??
              genericServerMessage,
          statusCode: err.response?.statusCode,
          code: code,
          retryAfterSeconds:
              retryAfterSeconds(data, code: code) ??
              (ApiErrorCodes.limitCodes.contains(code)
                  ? _retryAfterHeader(err.response?.headers)
                  : null),
          resetsAt: resetsAt(data),
          limitKind: limitKind(data),
        );
      case DioExceptionType.cancel:
      case DioExceptionType.unknown:
        // The cause is not known: keep its type for diagnosis.
        ErrorReporting.genericFallback('dio ${err.type.name}', err.error);
        return const UnexpectedException(message: unexpectedMessage);
    }
  }

  /// Reads `code` from the backend error body `{code, message, timestamp}`.
  static String? errorCode(Object? data) {
    if (data is Map) {
      final code = data['code'];
      if (code is String && code.isNotEmpty) return code;
    }
    return null;
  }

  /// The `retryAfterSeconds` of an error body or stream `error` event: an
  /// `AI_PROVIDER_BUSY` hint is kept only when it is a sane 1..60; the stage 8
  /// limits ([ApiErrorCodes.limitCodes]) allow up to a day.
  static int? retryAfterSeconds(Object? data, {String? code}) {
    if (data is Map) {
      final value = data['retryAfterSeconds'];
      final max = ApiErrorCodes.limitCodes.contains(code ?? errorCode(data))
          ? maxLimitWaitSeconds
          : 60;
      if (value is int && value >= 1 && value <= max) return value;
    }
    return null;
  }

  /// A day and a bit: the longest wait a limit can ask for.
  static const int maxLimitWaitSeconds = 90000;

  static int? _retryAfterHeader(Headers? headers) {
    final value = int.tryParse(headers?.value('retry-after')?.trim() ?? '');
    if (value == null || value < 1 || value > maxLimitWaitSeconds) return null;
    return value;
  }

  /// `resetsAt` of a `DAILY_LIMIT_REACHED` body or event (UTC), or `null`.
  static DateTime? resetsAt(Object? data) {
    if (data is Map) {
      final value = data['resetsAt'];
      if (value is String) return DateTime.tryParse(value)?.toUtc();
    }
    return null;
  }

  /// `kind` of a `DAILY_LIMIT_REACHED` body or event (`CHAT` or `IMAGE`).
  static String? limitKind(Object? data) {
    if (data is Map) {
      final value = data['kind'];
      if (value == ApiErrorCodes.limitChat ||
          value == ApiErrorCodes.limitImage) {
        return value as String;
      }
    }
    return null;
  }

  /// [backendMessage] for other callers (the stream `error` event).
  static String? backendMessage(Object? data) => _backendMessage(data);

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

import 'package:voxa/core/error/api_error_codes.dart';

/// Typed failures the UI can show. [message] is always human-readable and safe
/// to display; raw exception text and stack traces never reach the user.
sealed class AppException implements Exception {
  final String message;
  final int? statusCode;

  const AppException({required this.message, this.statusCode});

  /// Type and status only. This string reaches device logs (dio's
  /// `LogInterceptor` prints `DioException.toString()`, which embeds it), so
  /// it never carries [message]: a backend message may echo what the user
  /// typed.
  @override
  String toString() => '$runtimeType(statusCode: $statusCode)';
}

/// The backend answered with an error status or an unusable body.
class ServerException extends AppException {
  /// The backend error `code` (for example `EMAIL_TAKEN`), when the body had one.
  /// Logic branches on this, never on [message].
  final String? code;

  /// Seconds to wait before retrying: `AI_PROVIDER_BUSY` when the backend had
  /// a hint (1..60), and every 429 limit (`Retry-After`, up to a day).
  /// `null` otherwise.
  final int? retryAfterSeconds;

  /// `DAILY_LIMIT_REACHED` only: when the daily counts start again (UTC).
  final DateTime? resetsAt;

  /// `DAILY_LIMIT_REACHED` only: which limit, [ApiErrorCodes.limitChat] or
  /// [ApiErrorCodes.limitImage].
  final String? limitKind;

  const ServerException({
    required super.message,
    super.statusCode,
    this.code,
    this.retryAfterSeconds,
    this.resetsAt,
    this.limitKind,
  });

  /// The body is missing required fields or is not the expected JSON.
  const ServerException.invalidResponse()
    : code = null,
      retryAfterSeconds = null,
      resetsAt = null,
      limitKind = null,
      super(message: 'The server sent an unexpected response.');

  /// The daily limit of one kind is used up.
  bool get isDailyLimit => code == ApiErrorCodes.dailyLimitReached;

  /// Status and code only, never [message] (see [AppException.toString]).
  @override
  String toString() => 'ServerException(statusCode: $statusCode, code: $code)';
}

/// The backend could not be reached (offline, refused, timed out).
class NetworkException extends AppException {
  const NetworkException({required super.message, super.statusCode});
}

/// Anything else (cancelled request, unknown client error).
class UnexpectedException extends AppException {
  const UnexpectedException({required super.message, super.statusCode});
}

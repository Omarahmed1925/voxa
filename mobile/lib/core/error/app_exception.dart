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

  /// `AI_PROVIDER_BUSY` only: seconds to wait before retrying, when the
  /// backend had a hint (1..60). `null` otherwise.
  final int? retryAfterSeconds;

  const ServerException({
    required super.message,
    super.statusCode,
    this.code,
    this.retryAfterSeconds,
  });

  /// The body is missing required fields or is not the expected JSON.
  const ServerException.invalidResponse()
    : code = null,
      retryAfterSeconds = null,
      super(message: 'The server sent an unexpected response.');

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

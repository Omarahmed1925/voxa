/// Typed failures the UI can show. [message] is always human-readable and safe
/// to display; raw exception text and stack traces never reach the user.
sealed class AppException implements Exception {
  final String message;
  final int? statusCode;

  const AppException({required this.message, this.statusCode});

  @override
  String toString() =>
      '$runtimeType(statusCode: $statusCode, message: $message)';
}

/// The backend answered with an error status or an unusable body.
class ServerException extends AppException {
  /// The backend error `code` (for example `EMAIL_TAKEN`), when the body had one.
  /// Logic branches on this, never on [message].
  final String? code;

  const ServerException({required super.message, super.statusCode, this.code});

  /// The body is missing required fields or is not the expected JSON.
  const ServerException.invalidResponse()
    : code = null,
      super(message: 'The server sent an unexpected response.');

  @override
  String toString() =>
      'ServerException(statusCode: $statusCode, code: $code, message: $message)';
}

/// The backend could not be reached (offline, refused, timed out).
class NetworkException extends AppException {
  const NetworkException({required super.message, super.statusCode});
}

/// Anything else (cancelled request, unknown client error).
class UnexpectedException extends AppException {
  const UnexpectedException({required super.message, super.statusCode});
}

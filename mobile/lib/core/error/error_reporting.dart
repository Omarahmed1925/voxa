import 'package:flutter/foundation.dart';
import 'package:voxa/core/error/app_exception.dart';

/// The app's last-resort error handlers, installed once by `main`. They log
/// the error's **type** (and, for API errors, the status and code) through
/// `debugPrint`, never its message or stack: exception text can hold user
/// data such as an email, a title or a token. `ErrorWidget` still shows the
/// details on screen in debug builds.
abstract final class ErrorReporting {
  static void install() {
    FlutterError.onError = (details) =>
        debugPrint('Flutter error: ${describe(details.exception)}');
    PlatformDispatcher.instance.onError = (error, stack) {
      debugPrint('Uncaught error: ${describe(error)}');
      return true;
    };
  }

  /// Called where a failure is shown as the generic "Something went wrong"
  /// because its cause is unknown: logs [where] and the cause's **type** only
  /// (debug builds), so such a failure can be diagnosed later. Never the
  /// message: it could hold user data.
  static void genericFallback(String where, Object? cause) {
    if (!kDebugMode) return;
    debugPrint(
      'Generic error ($where): ${cause == null ? 'no cause' : describe(cause)}',
    );
  }

  /// A one-line, data-free description: `ServerException(401, INVALID_...)`
  /// or the runtime type.
  static String describe(Object error) => switch (error) {
    ServerException(:final statusCode, :final code) =>
      'ServerException($statusCode, ${code ?? 'no code'})',
    AppException(:final statusCode) => '${error.runtimeType}($statusCode)',
    _ => '${error.runtimeType}',
  };
}

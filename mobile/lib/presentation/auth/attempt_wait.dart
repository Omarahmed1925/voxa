import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';

/// "Too many attempts. Try again in 15 minutes." Never says whether an
/// account exists: the same text for every email.
String attemptWaitMessage(int? seconds) {
  if (seconds == null) return ApiErrorCodes.rateLimitedMessage;
  final minutes = (seconds / 60).ceil();
  return minutes <= 1
      ? 'Too many attempts. Try again in a minute.'
      : 'Too many attempts. Try again in $minutes minutes.';
}

/// A `RATE_LIMITED` failure, or `null`.
ServerException? rateLimited(Object? error) =>
    error is ServerException && error.code == ApiErrorCodes.rateLimited
    ? error
    : null;

/// The banner text of a form-level auth failure (the wait for a throttle).
String authErrorMessage(Object error) {
  final limited = rateLimited(error);
  if (limited != null) return attemptWaitMessage(limited.retryAfterSeconds);
  return error is AppException ? error.message : ApiErrorCodes.genericMessage;
}

/// Keeps a submit button disabled for the server's `Retry-After` after a
/// `RATE_LIMITED` answer (spec 008 AC17, AC25), and counts the wait down:
/// the banner's minutes follow the clock and the banner goes when the wait
/// ends, as the submit comes back.
mixin AttemptWait<T extends StatefulWidget> on State<T> {
  static const Duration _tick = Duration(seconds: 1);

  Timer? _waitTimer;
  int _remaining = 0;
  bool _waitEnded = false;

  /// The submit stays disabled while this is true.
  bool get waiting => _remaining > 0;

  /// Starts the wait when [error] is `RATE_LIMITED` with a wait.
  void waitIfThrottled(Object? error) {
    final limited = rateLimited(error);
    if (limited == null) return;
    final seconds = limited.retryAfterSeconds;
    if (seconds == null || seconds <= 0) {
      // A throttle without a wait (008 code review): show its banner even if
      // an earlier wait has ended.
      if (_waitEnded) setState(() => _waitEnded = false);
      return;
    }
    _waitTimer?.cancel();
    setState(() {
      _remaining = seconds;
      _waitEnded = false;
    });
    _waitTimer = Timer.periodic(_tick, (timer) {
      if (!mounted) {
        timer.cancel();
        return;
      }
      final shown = attemptWaitMessage(_remaining);
      _remaining--;
      if (_remaining <= 0) {
        timer.cancel();
        setState(() {
          _remaining = 0;
          _waitEnded = true;
        });
      } else if (attemptWaitMessage(_remaining) != shown) {
        // Rebuild only when the text changes (once a minute).
        setState(() {});
      }
    });
  }

  /// The form-level banner text for [error]: a throttle's wait as it counts
  /// down, `null` once that wait has ended (the submit is back), otherwise
  /// [authErrorMessage].
  String? waitAwareMessage(Object error) {
    if (rateLimited(error) != null) {
      if (waiting) return attemptWaitMessage(_remaining);
      if (_waitEnded) return null;
    }
    return authErrorMessage(error);
  }

  @override
  void dispose() {
    _waitTimer?.cancel();
    super.dispose();
  }
}

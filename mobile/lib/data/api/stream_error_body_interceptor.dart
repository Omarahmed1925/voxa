import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';

/// For `ResponseType.stream` requests dio leaves the body of an error status
/// unread (a [ResponseBody]), so [AuthInterceptor] and [ErrorInterceptor]
/// would not see the backend's `{code, ...}`: a 401 TOKEN_EXPIRED would look
/// like an unknown 401 and end the session instead of refreshing (research
/// 006 section 3). This runs **first** and replaces such a body with its
/// decoded JSON (or `null`), read with a size and time cap.
///
/// Only error statuses reach here, before any byte of a stream was handed to
/// the caller, so the refresh-and-replay of [AuthInterceptor] can never
/// replay a stream that already delivered data.
class StreamErrorBodyInterceptor extends Interceptor {
  /// Error bodies are small JSON objects; anything larger is not one.
  static const int maxBytes = 16 * 1024;
  static const Duration readTimeout = Duration(seconds: 10);

  @override
  Future<void> onError(
    DioException err,
    ErrorInterceptorHandler handler,
  ) async {
    final response = err.response;
    final data = response?.data;
    if (response == null || data is! ResponseBody) {
      handler.next(err);
      return;
    }
    handler.next(
      err.copyWith(
        response: Response<Object?>(
          data: await _decode(data.stream),
          requestOptions: response.requestOptions,
          statusCode: response.statusCode,
          statusMessage: response.statusMessage,
          headers: response.headers,
          extra: response.extra,
        ),
      ),
    );
  }

  @visibleForTesting
  static Future<Object?> decodeForTest(Stream<Uint8List> stream) =>
      _decode(stream);

  static Future<Object?> _decode(Stream<Uint8List> stream) async {
    final bytes = BytesBuilder(copy: false);
    final read = Completer<bool>();
    late final StreamSubscription<Uint8List> subscription;
    subscription = stream.listen(
      (chunk) {
        bytes.add(chunk);
        if (bytes.length > maxBytes && !read.isCompleted) {
          unawaited(subscription.cancel());
          read.complete(false);
        }
      },
      onError: (Object _) {
        if (!read.isCompleted) read.complete(false);
      },
      onDone: () {
        if (!read.isCompleted) read.complete(true);
      },
      cancelOnError: true,
    );
    final complete = await read.future.timeout(
      readTimeout,
      onTimeout: () {
        unawaited(subscription.cancel());
        return false;
      },
    );
    // Unreadable, too large, too slow, not JSON: the status alone is mapped.
    if (!complete) return null;
    try {
      return jsonDecode(utf8.decode(bytes.takeBytes()));
    } on FormatException {
      return null;
    }
  }
}

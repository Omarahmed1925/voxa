import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:voxa/core/auth/session_events.dart';
import 'package:voxa/core/storage/token_storage.dart';
import 'package:voxa/data/api/auth_interceptor.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/stream_error_body_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';

class DioFactory {
  const DioFactory._();

  static const Duration _timeout = Duration(seconds: 20);

  static BaseOptions _baseOptions(String baseUrl) => BaseOptions(
    baseUrl: baseUrl,
    connectTimeout: _timeout,
    receiveTimeout: _timeout,
    receiveDataWhenStatusError: true,
    responseType: ResponseType.json,
  );

  /// The app's client. Interceptor order: stream error bodies -> auth ->
  /// error mapping -> logger (dio runs `onError` in this order too, so the
  /// auth refresh sees a decoded body even for streamed requests).
  /// [refreshClient] comes from [createRefreshClient] and is used only by the
  /// [AuthInterceptor] to refresh tokens.
  static Dio create({
    required String baseUrl,
    required Dio refreshClient,
    required TokenStorage tokenStorage,
    required SessionEvents sessionEvents,
    void Function(Object object)? logPrint,
  }) {
    final dio = Dio(_baseOptions(baseUrl));
    dio.interceptors.add(StreamErrorBodyInterceptor());
    dio.interceptors.add(
      AuthInterceptor(
        dio: dio,
        refreshServices: WebServices(dio: refreshClient),
        tokenStorage: tokenStorage,
        sessionEvents: sessionEvents,
      ),
    );
    dio.interceptors.add(ErrorInterceptor());
    _addDebugLogger(dio, logPrint);
    return dio;
  }

  /// Same options, error mapping and logger, but **no** [AuthInterceptor], so a
  /// refresh can never trigger another refresh.
  static Dio createRefreshClient({
    required String baseUrl,
    void Function(Object object)? logPrint,
  }) {
    final dio = Dio(_baseOptions(baseUrl));
    dio.interceptors.add(ErrorInterceptor());
    _addDebugLogger(dio, logPrint);
    return dio;
  }

  static void _debugPrintLine(Object object) => debugPrint(object.toString());

  /// Debug builds only; release builds log nothing. Headers and bodies are
  /// never logged, so passwords and tokens cannot end up in logs: switched off
  /// rather than redacted, which is safe by construction.
  static void _addDebugLogger(Dio dio, void Function(Object object)? logPrint) {
    if (!kDebugMode) return;
    const requestHeader = false;
    const responseHeader = false;
    const requestBody = false;
    const responseBody = false;
    dio.interceptors.add(
      LogInterceptor(
        requestHeader: requestHeader,
        responseHeader: responseHeader,
        requestBody: requestBody,
        responseBody: responseBody,
        // Production: Flutter's debugPrint (dio's documented choice), which
        // tests can capture without injecting anything. Errors print as
        // `DioException ... Error: ServerException(statusCode, code)`.
        logPrint: logPrint ?? _debugPrintLine,
      ),
    );
  }
}

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:voxa/data/api/error_interceptor.dart';

class DioFactory {
  const DioFactory._();

  static const Duration _timeout = Duration(seconds: 20);

  static Dio create({required String baseUrl}) {
    final dio = Dio(
      BaseOptions(
        baseUrl: baseUrl,
        connectTimeout: _timeout,
        receiveTimeout: _timeout,
        receiveDataWhenStatusError: true,
        responseType: ResponseType.json,
      ),
    );
    dio.interceptors.add(ErrorInterceptor());
    // Debug builds only; release builds log nothing. Headers are never logged so
    // auth tokens (stage 2) cannot end up in logs.
    if (kDebugMode) {
      dio.interceptors.add(
        LogInterceptor(
          requestHeader: false,
          responseHeader: false,
          requestBody: true,
          responseBody: true,
        ),
      );
    }
    return dio;
  }
}

import 'package:dio/dio.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/error_interceptor.dart';

/// Runs one API call and translates failures once, below the repositories:
/// callers only ever see [AppException]. [ErrorInterceptor] has already put the
/// mapped exception into [DioException.error]; this unwraps it (or maps it, if
/// the interceptor did not run).
Future<T> apiCall<T>(Future<T> Function() request) async {
  try {
    return await request();
  } on DioException catch (e) {
    final error = e.error;
    throw error is AppException ? error : ErrorInterceptor.map(e);
  }
}

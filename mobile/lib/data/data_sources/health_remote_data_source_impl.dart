import 'package:dio/dio.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/health_remote_data_source.dart';
import 'package:voxa/data/mappers/health_mapper.dart';
import 'package:voxa/domain/models/backend_health.dart';

class HealthRemoteDataSourceImpl implements HealthRemoteDataSource {
  final WebServices webServices;

  HealthRemoteDataSourceImpl({required this.webServices});

  @override
  Future<BackendHealth> checkHealth() async {
    try {
      final dto = await webServices.getHealth();
      return dto.toBackendHealth();
    } on DioException catch (e) {
      // ErrorInterceptor already mapped the failure; unwrap it so callers only see AppException.
      final error = e.error;
      throw error is AppException ? error : ErrorInterceptor.map(e);
    }
  }
}

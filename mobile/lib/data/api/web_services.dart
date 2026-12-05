import 'package:dio/dio.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/dto/health_response_dto.dart';

/// Thin hand-written wrapper over [Dio]: one method per endpoint, DTOs only.
class WebServices {
  final Dio dio;

  WebServices({required this.dio});

  Future<HealthResponseDto> getHealth() async {
    final response = await dio.get<Object?>(ApiEndpoints.health);
    final data = response.data;
    if (data is! Map<String, dynamic>) {
      throw const ServerException.invalidResponse();
    }
    return HealthResponseDto.fromJson(data);
  }
}

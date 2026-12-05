import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/dto/health_response_dto.dart';
import 'package:voxa/domain/models/backend_health.dart';

extension HealthMapper on HealthResponseDto {
  BackendHealth toBackendHealth() {
    final status = this.status;
    final version = this.version;
    final parsedTime = time == null ? null : DateTime.tryParse(time!);
    if (status == null || version == null || parsedTime == null) {
      throw const ServerException.invalidResponse();
    }
    return BackendHealth(status: status, version: version, time: parsedTime);
  }
}

import 'package:voxa/data/api/api_call.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/health_remote_data_source.dart';
import 'package:voxa/data/mappers/health_mapper.dart';
import 'package:voxa/domain/models/backend_health.dart';

class HealthRemoteDataSourceImpl implements HealthRemoteDataSource {
  final WebServices webServices;

  HealthRemoteDataSourceImpl({required this.webServices});

  @override
  Future<BackendHealth> checkHealth() =>
      apiCall(() async => (await webServices.getHealth()).toBackendHealth());
}

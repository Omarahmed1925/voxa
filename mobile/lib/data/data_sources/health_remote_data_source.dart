import 'package:voxa/domain/models/backend_health.dart';

abstract class HealthRemoteDataSource {
  Future<BackendHealth> checkHealth();
}

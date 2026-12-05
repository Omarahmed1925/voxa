import 'package:voxa/domain/models/backend_health.dart';

abstract class HealthRepo {
  Future<BackendHealth> checkHealth();
}

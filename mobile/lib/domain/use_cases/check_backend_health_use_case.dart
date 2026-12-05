import 'package:voxa/domain/models/backend_health.dart';
import 'package:voxa/domain/repositories/health_repo.dart';

class CheckBackendHealthUseCase {
  final HealthRepo healthRepo;

  CheckBackendHealthUseCase({required this.healthRepo});

  Future<BackendHealth> invoke() => healthRepo.checkHealth();
}

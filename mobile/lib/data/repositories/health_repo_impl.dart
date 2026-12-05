import 'package:voxa/data/data_sources/health_remote_data_source.dart';
import 'package:voxa/domain/models/backend_health.dart';
import 'package:voxa/domain/repositories/health_repo.dart';

class HealthRepoImpl implements HealthRepo {
  final HealthRemoteDataSource remoteDataSource;

  HealthRepoImpl({required this.remoteDataSource});

  @override
  Future<BackendHealth> checkHealth() => remoteDataSource.checkHealth();
}

import 'package:dio/dio.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/health_remote_data_source.dart';
import 'package:voxa/data/data_sources/health_remote_data_source_impl.dart';
import 'package:voxa/data/repositories/health_repo_impl.dart';
import 'package:voxa/domain/repositories/health_repo.dart';
import 'package:voxa/domain/use_cases/check_backend_health_use_case.dart';

// The dependency graph lives here and only here. Implementations are wired once;
// everything else depends on the abstractions. Tests swap any layer with overrides.

final dioProvider = Provider<Dio>((ref) {
  final dio = DioFactory.create(baseUrl: AppConfig.apiBaseUrl);
  ref.onDispose(dio.close);
  return dio;
});

final webServicesProvider = Provider<WebServices>(
  (ref) => WebServices(dio: ref.watch(dioProvider)),
);

final healthRemoteDataSourceProvider = Provider<HealthRemoteDataSource>(
  (ref) =>
      HealthRemoteDataSourceImpl(webServices: ref.watch(webServicesProvider)),
);

final healthRepoProvider = Provider<HealthRepo>(
  (ref) => HealthRepoImpl(
    remoteDataSource: ref.watch(healthRemoteDataSourceProvider),
  ),
);

final checkBackendHealthUseCaseProvider = Provider<CheckBackendHealthUseCase>(
  (ref) => CheckBackendHealthUseCase(healthRepo: ref.watch(healthRepoProvider)),
);

import 'package:voxa/data/data_sources/usage_remote_data_source.dart';
import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/domain/repositories/usage_repo.dart';

/// Remote only: usage is never cached on the device.
class UsageRepoImpl implements UsageRepo {
  final UsageRemoteDataSource remoteDataSource;

  UsageRepoImpl({required this.remoteDataSource});

  @override
  Future<Usage> usage() => remoteDataSource.usage();
}

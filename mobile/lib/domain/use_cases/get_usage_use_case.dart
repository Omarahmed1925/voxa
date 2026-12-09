import 'package:voxa/domain/models/usage.dart';
import 'package:voxa/domain/repositories/usage_repo.dart';

class GetUsageUseCase {
  final UsageRepo usageRepo;

  GetUsageUseCase({required this.usageRepo});

  Future<Usage> invoke() => usageRepo.usage();
}

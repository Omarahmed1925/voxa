import 'package:voxa/domain/models/feature_flags.dart';
import 'package:voxa/domain/repositories/image_repo.dart';

class GetFeatureFlagsUseCase {
  final ImageRepo imageRepo;

  GetFeatureFlagsUseCase({required this.imageRepo});

  Future<FeatureFlags> invoke() => imageRepo.featureFlags();
}

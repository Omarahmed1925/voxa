import 'package:voxa/domain/models/user.dart';
import 'package:voxa/domain/repositories/ai_consent_repo.dart';

class AgreeToAiUseCase {
  final AiConsentRepo aiConsentRepo;

  AgreeToAiUseCase({required this.aiConsentRepo});

  Future<User> invoke(int version) => aiConsentRepo.agree(version);
}

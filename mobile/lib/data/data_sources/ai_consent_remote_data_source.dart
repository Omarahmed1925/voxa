import 'package:voxa/domain/models/user.dart';

/// `POST /api/v1/me/ai-consent`. Needs the access token; failures are
/// `AppException`s.
abstract class AiConsentRemoteDataSource {
  Future<User> agree(int version);
}

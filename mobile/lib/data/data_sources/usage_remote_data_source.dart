import 'package:voxa/domain/models/usage.dart';

/// `GET /api/v1/me/usage`. Needs the access token (added by the auth
/// interceptor); failures are `AppException`s.
abstract class UsageRemoteDataSource {
  Future<Usage> usage();
}

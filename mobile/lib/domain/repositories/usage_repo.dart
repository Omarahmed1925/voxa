import 'package:voxa/domain/models/usage.dart';

/// Today's usage and the server's feature flags. Every failure is an
/// `AppException`.
abstract class UsageRepo {
  /// `GET /me/usage`: one request for both the flags and the counts.
  Future<Usage> usage();
}

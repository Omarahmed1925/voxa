import 'package:voxa/domain/models/user.dart';

/// The first-use AI consent (spec 010). Every failure is an `AppException`.
abstract class AiConsentRepo {
  /// Records that the user agreed to consent text [version]; returns the
  /// user as the server now sees them.
  Future<User> agree(int version);
}

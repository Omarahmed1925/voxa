import 'package:voxa/domain/models/user.dart';

/// A user plus a fresh token pair, as returned by register/login. Stays inside
/// the data layer: the repository stores the tokens and hands out only [user].
class AuthSession {
  final User user;
  final String accessToken;
  final String refreshToken;

  const AuthSession({
    required this.user,
    required this.accessToken,
    required this.refreshToken,
  });

  @override
  String toString() => 'AuthSession(user: ${user.id}, tokens: ****)';
}

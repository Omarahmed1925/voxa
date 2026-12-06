import 'package:voxa/data/dto/user_dto.dart';

/// Wire format of `AuthResponse` (register, login, refresh).
class AuthResponseDto {
  final String? accessToken;
  final String? refreshToken;
  final UserDto? user;

  const AuthResponseDto({this.accessToken, this.refreshToken, this.user});

  factory AuthResponseDto.fromJson(Map<String, dynamic> json) {
    final user = json['user'];
    return AuthResponseDto(
      accessToken: _stringOrNull(json['accessToken']),
      refreshToken: _stringOrNull(json['refreshToken']),
      user: user is Map<String, dynamic> ? UserDto.fromJson(user) : null,
    );
  }

  static String? _stringOrNull(Object? value) =>
      value is String && value.isNotEmpty ? value : null;

  @override
  String toString() => 'AuthResponseDto(tokens: ****)';
}

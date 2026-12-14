/// Wire format of `UserResponse`. Nullable fields: the mapper decides what is
/// required, so a malformed body is reported once.
class UserDto {
  final String? id;
  final String? email;
  final String? displayName;
  final String? createdAt;
  final bool? aiConsent;

  const UserDto({
    this.id,
    this.email,
    this.displayName,
    this.createdAt,
    this.aiConsent,
  });

  factory UserDto.fromJson(Map<String, dynamic> json) {
    return UserDto(
      id: _stringOrNull(json['id']),
      email: _stringOrNull(json['email']),
      displayName: _stringOrNull(json['displayName']),
      createdAt: _stringOrNull(json['createdAt']),
      aiConsent: json['aiConsent'] is bool ? json['aiConsent'] as bool : null,
    );
  }

  static String? _stringOrNull(Object? value) => value is String ? value : null;
}

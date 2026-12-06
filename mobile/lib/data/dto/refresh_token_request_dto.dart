/// Body of `POST /auth/refresh` and `POST /auth/logout`.
class RefreshTokenRequestDto {
  final String refreshToken;

  const RefreshTokenRequestDto({required this.refreshToken});

  Map<String, dynamic> toJson() => {'refreshToken': refreshToken};

  @override
  String toString() => 'RefreshTokenRequestDto(refreshToken: ****)';
}

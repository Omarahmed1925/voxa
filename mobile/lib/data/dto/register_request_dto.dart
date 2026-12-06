class RegisterRequestDto {
  final String email;
  final String password;
  final String displayName;

  const RegisterRequestDto({
    required this.email,
    required this.password,
    required this.displayName,
  });

  Map<String, dynamic> toJson() => {
    'email': email,
    'password': password,
    'displayName': displayName,
  };

  @override
  String toString() => 'RegisterRequestDto(password: ****)';
}

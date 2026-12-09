/// Body of `DELETE /me`.
class DeleteAccountRequestDto {
  final String password;

  const DeleteAccountRequestDto({required this.password});

  Map<String, dynamic> toJson() => {'password': password};

  @override
  String toString() => 'DeleteAccountRequestDto(password: ****)';
}

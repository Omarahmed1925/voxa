/// `PATCH /conversations/{id}` body.
class RenameConversationRequestDto {
  final String title;

  const RenameConversationRequestDto({required this.title});

  Map<String, dynamic> toJson() => {'title': title};
}

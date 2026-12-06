/// `POST /conversations` body. A `null` title is left out, so the server
/// uses its default.
class CreateConversationRequestDto {
  final String? title;

  const CreateConversationRequestDto({this.title});

  Map<String, dynamic> toJson() => {'title': ?title};
}

/// Wire format of `ConversationResponse`. Nullable fields: the mapper decides
/// what is required, so a malformed body is reported once.
class ConversationDto {
  final String? id;
  final String? title;
  final String? createdAt;
  final String? updatedAt;

  const ConversationDto({this.id, this.title, this.createdAt, this.updatedAt});

  factory ConversationDto.fromJson(Map<String, dynamic> json) =>
      ConversationDto(
        id: _string(json['id']),
        title: _string(json['title']),
        createdAt: _string(json['createdAt']),
        updatedAt: _string(json['updatedAt']),
      );

  static String? _string(Object? value) => value is String ? value : null;
}

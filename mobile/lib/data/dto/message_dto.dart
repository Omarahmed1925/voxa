/// Wire format of `MessageResponse`. Nullable fields: the mapper decides what
/// is required.
class MessageDto {
  final String? id;
  final String? role;
  final String? type;
  final String? content;
  final String? imageUrl;
  final String? createdAt;

  const MessageDto({
    this.id,
    this.role,
    this.type,
    this.content,
    this.imageUrl,
    this.createdAt,
  });

  factory MessageDto.fromJson(Map<String, dynamic> json) => MessageDto(
    id: _string(json['id']),
    role: _string(json['role']),
    type: _string(json['type']),
    content: _string(json['content']),
    imageUrl: _string(json['imageUrl']),
    createdAt: _string(json['createdAt']),
  );

  static String? _string(Object? value) => value is String ? value : null;
}

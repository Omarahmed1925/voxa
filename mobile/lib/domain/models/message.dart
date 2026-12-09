/// Who wrote a [Message].
enum MessageRole { user, assistant }

/// What a [Message] shows: text, or a generated image (stage 7).
enum MessageType { text, image }

/// One chat message. [content] is user data (prompts and AI replies): it is
/// never logged. For an image message, [content] is the prompt it was made
/// from and [imageUrl] the relative API path of the image.
class Message {
  final String id;
  final MessageRole role;
  final String content;
  final DateTime createdAt;
  final MessageType type;
  final String? imageUrl;

  const Message({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.type = MessageType.text,
    this.imageUrl,
  });

  bool get isUser => role == MessageRole.user;

  bool get isImage => type == MessageType.image && imageUrl != null;

  @override
  bool operator ==(Object other) =>
      other is Message &&
      other.id == id &&
      other.role == role &&
      other.content == content &&
      other.createdAt == createdAt &&
      other.type == type &&
      other.imageUrl == imageUrl;

  @override
  int get hashCode => Object.hash(id, role, content, createdAt, type, imageUrl);

  /// No content: it is user data and must not reach logs.
  @override
  String toString() => 'Message(id: $id, role: ${role.name}, ${type.name})';
}

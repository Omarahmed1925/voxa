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

  /// The user reported this assistant message (spec 010): the chat hides it
  /// behind a notice until the user chooses to show it.
  final bool reported;

  const Message({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
    this.type = MessageType.text,
    this.imageUrl,
    this.reported = false,
  });

  Message copyWith({bool? reported}) => Message(
    id: id,
    role: role,
    content: content,
    createdAt: createdAt,
    type: type,
    imageUrl: imageUrl,
    reported: reported ?? this.reported,
  );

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
      other.imageUrl == imageUrl &&
      other.reported == reported;

  @override
  int get hashCode =>
      Object.hash(id, role, content, createdAt, type, imageUrl, reported);

  /// No content: it is user data and must not reach logs.
  @override
  String toString() => 'Message(id: $id, role: ${role.name}, ${type.name})';
}

/// Who wrote a [Message].
enum MessageRole { user, assistant }

/// One chat message. [content] is user data (prompts and AI replies): it is
/// never logged.
class Message {
  final String id;
  final MessageRole role;
  final String content;
  final DateTime createdAt;

  const Message({
    required this.id,
    required this.role,
    required this.content,
    required this.createdAt,
  });

  bool get isUser => role == MessageRole.user;

  @override
  bool operator ==(Object other) =>
      other is Message &&
      other.id == id &&
      other.role == role &&
      other.content == content &&
      other.createdAt == createdAt;

  @override
  int get hashCode => Object.hash(id, role, content, createdAt);

  /// No content: it is user data and must not reach logs.
  @override
  String toString() => 'Message(id: $id, role: ${role.name})';
}

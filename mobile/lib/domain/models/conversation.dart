/// One of the signed-in user's conversations. [title] is user data: it is
/// never logged.
class Conversation {
  final String id;
  final String title;
  final DateTime createdAt;

  /// Last activity; the list is ordered by it, newest first.
  final DateTime updatedAt;

  const Conversation({
    required this.id,
    required this.title,
    required this.createdAt,
    required this.updatedAt,
  });

  Conversation copyWith({String? title, DateTime? updatedAt}) => Conversation(
    id: id,
    title: title ?? this.title,
    createdAt: createdAt,
    updatedAt: updatedAt ?? this.updatedAt,
  );

  @override
  bool operator ==(Object other) =>
      other is Conversation &&
      other.id == id &&
      other.title == title &&
      other.createdAt == createdAt &&
      other.updatedAt == updatedAt;

  @override
  int get hashCode => Object.hash(id, title, createdAt, updatedAt);

  /// No title: it is user data and must not reach logs.
  @override
  String toString() => 'Conversation(id: $id)';
}

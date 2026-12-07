class ChatRequestDto {
  final String content;

  /// One per send, reused on Retry: the backend returns a completed send with
  /// the same id instead of running it twice.
  final String? clientMessageId;

  const ChatRequestDto({required this.content, this.clientMessageId});

  Map<String, dynamic> toJson() => {
    'content': content,
    'clientMessageId': ?clientMessageId,
  };

  @override
  String toString() => 'ChatRequestDto(content: ****)';
}

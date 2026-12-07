class ChatRequestDto {
  final String content;

  const ChatRequestDto({required this.content});

  Map<String, dynamic> toJson() => {'content': content};

  @override
  String toString() => 'ChatRequestDto(content: ****)';
}

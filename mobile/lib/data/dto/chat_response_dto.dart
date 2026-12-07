import 'package:voxa/data/dto/conversation_dto.dart';
import 'package:voxa/data/dto/message_dto.dart';

/// Wire format of `ChatResponse`.
class ChatResponseDto {
  final MessageDto? userMessage;
  final MessageDto? assistantMessage;
  final ConversationDto? conversation;

  const ChatResponseDto({
    this.userMessage,
    this.assistantMessage,
    this.conversation,
  });

  factory ChatResponseDto.fromJson(Map<String, dynamic> json) {
    final user = json['userMessage'];
    final assistant = json['assistantMessage'];
    final conversation = json['conversation'];
    return ChatResponseDto(
      userMessage: user is Map<String, dynamic>
          ? MessageDto.fromJson(user)
          : null,
      assistantMessage: assistant is Map<String, dynamic>
          ? MessageDto.fromJson(assistant)
          : null,
      conversation: conversation is Map<String, dynamic>
          ? ConversationDto.fromJson(conversation)
          : null,
    );
  }
}

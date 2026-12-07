import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/dto/chat_response_dto.dart';
import 'package:voxa/data/dto/message_dto.dart';
import 'package:voxa/data/dto/message_page_dto.dart';
import 'package:voxa/data/mappers/conversation_mapper.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/message.dart';
import 'package:voxa/domain/models/message_page.dart';

extension MessageMapper on MessageDto {
  /// Throws [ServerException.invalidResponse] when a field is missing, the
  /// role is unknown or the date does not parse. Never includes the content.
  Message toMessage() {
    final id = this.id;
    final content = this.content;
    final created = createdAt == null ? null : DateTime.tryParse(createdAt!);
    final role = switch (this.role) {
      'USER' => MessageRole.user,
      'ASSISTANT' => MessageRole.assistant,
      _ => null,
    };
    if (id == null ||
        id.isEmpty ||
        content == null ||
        created == null ||
        role == null) {
      throw const ServerException.invalidResponse();
    }
    return Message(id: id, role: role, content: content, createdAt: created);
  }
}

extension MessagePageMapper on MessagePageDto {
  /// Image messages (stage 7) are skipped for now: text chat only.
  MessagePage toMessagePage() {
    final items = this.items;
    final hasMore = this.hasMore;
    if (items == null || hasMore == null) {
      throw const ServerException.invalidResponse();
    }
    return MessagePage(
      items: [
        for (final item in items)
          if (item.type == null || item.type == 'TEXT') item.toMessage(),
      ],
      hasMore: hasMore,
    );
  }
}

extension ChatResponseMapper on ChatResponseDto {
  ChatExchange toChatExchange() {
    final user = userMessage;
    final assistant = assistantMessage;
    final conversation = this.conversation;
    if (user == null || assistant == null || conversation == null) {
      throw const ServerException.invalidResponse();
    }
    return ChatExchange(
      userMessage: user.toMessage(),
      assistantMessage: assistant.toMessage(),
      conversation: conversation.toConversation(),
    );
  }
}

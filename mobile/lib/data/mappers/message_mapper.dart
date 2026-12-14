import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/dto/chat_response_dto.dart';
import 'package:voxa/data/dto/message_dto.dart';
import 'package:voxa/data/dto/message_page_dto.dart';
import 'package:voxa/data/mappers/conversation_mapper.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/message.dart';
import 'package:voxa/domain/models/message_page.dart';

extension MessageMapper on MessageDto {
  /// Throws [ServerException.invalidResponse] when a field is missing, the
  /// role or type is unknown, the date does not parse, or an image message
  /// has no image path of this API. Never includes the content.
  Message toMessage() {
    final id = this.id;
    final content = this.content;
    final created = createdAt == null ? null : DateTime.tryParse(createdAt!);
    final role = switch (this.role) {
      'USER' => MessageRole.user,
      'ASSISTANT' => MessageRole.assistant,
      _ => null,
    };
    final type = switch (this.type) {
      null || 'TEXT' => MessageType.text,
      'IMAGE' => MessageType.image,
      _ => null,
    };
    final imageUrl = type == MessageType.image ? this.imageUrl : null;
    if (id == null ||
        id.isEmpty ||
        content == null ||
        created == null ||
        role == null ||
        type == null ||
        (type == MessageType.image && !ApiEndpoints.isImagePath(imageUrl))) {
      throw const ServerException.invalidResponse();
    }
    return Message(
      id: id,
      role: role,
      content: content,
      createdAt: created,
      type: type,
      imageUrl: imageUrl,
      reported: reported ?? false,
    );
  }
}

extension MessagePageMapper on MessagePageDto {
  /// Message types this app does not know (a newer server) are skipped.
  MessagePage toMessagePage() {
    final items = this.items;
    final hasMore = this.hasMore;
    if (items == null || hasMore == null) {
      throw const ServerException.invalidResponse();
    }
    return MessagePage(
      items: [
        for (final item in items)
          if (item.type == null || item.type == 'TEXT' || item.type == 'IMAGE')
            item.toMessage(),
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

import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/dto/conversation_dto.dart';
import 'package:voxa/data/dto/conversation_page_dto.dart';
import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/conversation_page.dart';

extension ConversationMapper on ConversationDto {
  /// Throws [ServerException.invalidResponse] when a field is missing or a
  /// date does not parse. The message never contains the title.
  Conversation toConversation() {
    final id = this.id;
    final title = this.title;
    final created = createdAt == null ? null : DateTime.tryParse(createdAt!);
    final updated = updatedAt == null ? null : DateTime.tryParse(updatedAt!);
    if (id == null ||
        id.isEmpty ||
        title == null ||
        created == null ||
        updated == null) {
      throw const ServerException.invalidResponse();
    }
    return Conversation(
      id: id,
      title: title,
      createdAt: created,
      updatedAt: updated,
    );
  }
}

extension ConversationPageMapper on ConversationPageDto {
  ConversationPage toConversationPage() {
    final items = this.items;
    final page = this.page;
    final size = this.size;
    final hasNext = this.hasNext;
    if (items == null || page == null || size == null || hasNext == null) {
      throw const ServerException.invalidResponse();
    }
    return ConversationPage(
      items: [for (final item in items) item.toConversation()],
      page: page,
      size: size,
      hasNext: hasNext,
    );
  }
}

import 'package:voxa/domain/models/message.dart';

/// One page of messages. Pages go newest to oldest; [items] are chronological
/// (oldest first). For older messages pass `before: items.first.id`.
class MessagePage {
  final List<Message> items;
  final bool hasMore;

  const MessagePage({required this.items, required this.hasMore});
}

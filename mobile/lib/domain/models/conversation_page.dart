import 'package:voxa/domain/models/conversation.dart';

/// One page of conversations, newest activity first. There is no total count;
/// [hasNext] says whether to ask for page `page + 1`.
class ConversationPage {
  final List<Conversation> items;
  final int page;
  final int size;
  final bool hasNext;

  const ConversationPage({
    required this.items,
    required this.page,
    required this.size,
    required this.hasNext,
  });
}

import 'package:voxa/domain/models/conversation_page.dart';
import 'package:voxa/domain/repositories/conversation_repo.dart';

class ListConversationsUseCase {
  final ConversationRepo conversationRepo;

  ListConversationsUseCase({required this.conversationRepo});

  Future<ConversationPage> invoke({required int page, required int size}) =>
      conversationRepo.list(page: page, size: size);
}

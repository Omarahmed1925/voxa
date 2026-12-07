import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/repositories/conversation_repo.dart';

class RenameConversationUseCase {
  final ConversationRepo conversationRepo;

  RenameConversationUseCase({required this.conversationRepo});

  Future<Conversation> invoke(String id, String title) =>
      conversationRepo.rename(id, title);
}

import 'package:voxa/domain/repositories/conversation_repo.dart';

class DeleteConversationUseCase {
  final ConversationRepo conversationRepo;

  DeleteConversationUseCase({required this.conversationRepo});

  Future<void> invoke(String id) => conversationRepo.delete(id);
}

import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/repositories/conversation_repo.dart';

class CreateConversationUseCase {
  final ConversationRepo conversationRepo;

  CreateConversationUseCase({required this.conversationRepo});

  Future<Conversation> invoke({String? title}) =>
      conversationRepo.create(title: title);
}

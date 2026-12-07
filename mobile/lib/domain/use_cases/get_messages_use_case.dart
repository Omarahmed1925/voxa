import 'package:voxa/domain/models/message_page.dart';
import 'package:voxa/domain/repositories/chat_repo.dart';

class GetMessagesUseCase {
  final ChatRepo chatRepo;

  GetMessagesUseCase({required this.chatRepo});

  Future<MessagePage> invoke(
    String conversationId, {
    String? before,
    required int size,
  }) => chatRepo.messages(conversationId, before: before, size: size);
}

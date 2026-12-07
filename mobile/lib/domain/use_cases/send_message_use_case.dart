import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/repositories/chat_repo.dart';

class SendMessageUseCase {
  final ChatRepo chatRepo;

  SendMessageUseCase({required this.chatRepo});

  Future<ChatExchange> invoke(String conversationId, String content) =>
      chatRepo.send(conversationId, content);
}

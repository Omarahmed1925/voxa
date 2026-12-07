import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/repositories/chat_repo.dart';

class StreamMessageUseCase {
  final ChatRepo chatRepo;

  StreamMessageUseCase({required this.chatRepo});

  Stream<ChatStreamEvent> invoke(
    String conversationId,
    String content, {
    required String clientMessageId,
  }) => chatRepo.stream(
    conversationId,
    content,
    clientMessageId: clientMessageId,
  );
}

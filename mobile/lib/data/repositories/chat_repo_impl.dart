import 'package:voxa/data/data_sources/chat_remote_data_source.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/message_page.dart';
import 'package:voxa/domain/repositories/chat_repo.dart';

/// Remote only: messages are not cached offline.
class ChatRepoImpl implements ChatRepo {
  final ChatRemoteDataSource remoteDataSource;

  ChatRepoImpl({required this.remoteDataSource});

  @override
  Future<MessagePage> messages(
    String conversationId, {
    String? before,
    required int size,
  }) => remoteDataSource.messages(conversationId, before: before, size: size);

  @override
  Future<ChatExchange> send(String conversationId, String content) =>
      remoteDataSource.send(conversationId, content);

  @override
  Stream<ChatStreamEvent> stream(
    String conversationId,
    String content, {
    required String clientMessageId,
  }) => remoteDataSource.stream(
    conversationId,
    content,
    clientMessageId: clientMessageId,
  );
}

import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/message_page.dart';

/// `/api/v1/conversations/{id}/messages` and `/chat`. Needs the access token
/// (added by the auth interceptor); failures are `AppException`s.
abstract class ChatRemoteDataSource {
  Future<MessagePage> messages(
    String conversationId, {
    String? before,
    required int size,
  });

  Future<ChatExchange> send(String conversationId, String content);

  /// Streams the reply (see [ChatStreamEvent]). Cancelling the subscription
  /// aborts the request or closes the open stream.
  Stream<ChatStreamEvent> stream(
    String conversationId,
    String content, {
    required String clientMessageId,
  });
}

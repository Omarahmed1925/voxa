import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/message_page.dart';

/// Messages of the signed-in user's conversations. Every failure is an
/// `AppException`. The app never talks to the AI provider itself.
abstract class ChatRepo {
  /// [before] is the id of the oldest message already held, or `null` for the
  /// newest page.
  Future<MessagePage> messages(
    String conversationId, {
    String? before,
    required int size,
  });

  /// [content] is already trimmed and valid. Nothing is stored on failure, so
  /// resending the same text never duplicates it.
  /// Not streamed. Kept as the fallback; the Assistant screen streams.
  Future<ChatExchange> send(String conversationId, String content);

  /// Sends [content] and streams the reply: deltas, then exactly one done or
  /// failed event; never throws. Only a completed reply is stored, so a retry
  /// with the same [clientMessageId] after a failure starts a fresh turn,
  /// and after a lost `done` returns the stored turn. Cancelling the
  /// subscription stops the request.
  Stream<ChatStreamEvent> stream(
    String conversationId,
    String content, {
    required String clientMessageId,
  });
}

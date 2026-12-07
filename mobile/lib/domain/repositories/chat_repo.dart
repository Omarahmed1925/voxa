import 'package:voxa/domain/models/chat_exchange.dart';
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
  Future<ChatExchange> send(String conversationId, String content);
}

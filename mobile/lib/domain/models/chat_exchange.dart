import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/message.dart';

/// The result of a sent message: both stored messages and the updated
/// conversation (title and activity time may have changed).
class ChatExchange {
  final Message userMessage;
  final Message assistantMessage;
  final Conversation conversation;

  const ChatExchange({
    required this.userMessage,
    required this.assistantMessage,
    required this.conversation,
  });
}

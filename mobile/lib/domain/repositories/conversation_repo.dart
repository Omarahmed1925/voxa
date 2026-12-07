import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/conversation_page.dart';

/// The signed-in user's conversations. Every failure is an `AppException`;
/// a conversation that is gone (deleted elsewhere) is a `ServerException`
/// with the code `CONVERSATION_NOT_FOUND`.
abstract class ConversationRepo {
  Future<ConversationPage> list({required int page, required int size});

  /// [title] `null` lets the server use its default ("New chat").
  Future<Conversation> create({String? title});

  /// [title] is already trimmed and valid (`ConversationRules`).
  Future<Conversation> rename(String id, String title);

  /// Permanent.
  Future<void> delete(String id);
}

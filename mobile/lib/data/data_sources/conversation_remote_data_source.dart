import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/conversation_page.dart';

/// `/api/v1/conversations`. Every call needs the access token, which the
/// auth interceptor adds; failures are `AppException`s.
abstract class ConversationRemoteDataSource {
  Future<ConversationPage> list({required int page, required int size});

  Future<Conversation> create({String? title});

  Future<Conversation> rename(String id, String title);

  Future<void> delete(String id);
}

import 'package:voxa/data/data_sources/conversation_remote_data_source.dart';
import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/conversation_page.dart';
import 'package:voxa/domain/repositories/conversation_repo.dart';

/// Remote only for now: there is no offline cache of conversations.
class ConversationRepoImpl implements ConversationRepo {
  final ConversationRemoteDataSource remoteDataSource;

  ConversationRepoImpl({required this.remoteDataSource});

  @override
  Future<ConversationPage> list({required int page, required int size}) =>
      remoteDataSource.list(page: page, size: size);

  @override
  Future<Conversation> create({String? title}) =>
      remoteDataSource.create(title: title);

  @override
  Future<Conversation> rename(String id, String title) =>
      remoteDataSource.rename(id, title);

  @override
  Future<void> delete(String id) => remoteDataSource.delete(id);
}

import 'package:voxa/data/api/api_call.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/conversation_remote_data_source.dart';
import 'package:voxa/data/dto/create_conversation_request_dto.dart';
import 'package:voxa/data/dto/rename_conversation_request_dto.dart';
import 'package:voxa/data/mappers/conversation_mapper.dart';
import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/conversation_page.dart';

class ConversationRemoteDataSourceImpl implements ConversationRemoteDataSource {
  final WebServices webServices;

  ConversationRemoteDataSourceImpl({required this.webServices});

  @override
  Future<ConversationPage> list({required int page, required int size}) =>
      apiCall(
        () async => (await webServices.getConversations(
          page: page,
          size: size,
        )).toConversationPage(),
      );

  @override
  Future<Conversation> create({String? title}) => apiCall(
    () async => (await webServices.createConversation(
      CreateConversationRequestDto(title: title),
    )).toConversation(),
  );

  @override
  Future<Conversation> rename(String id, String title) => apiCall(
    () async => (await webServices.renameConversation(
      id,
      RenameConversationRequestDto(title: title),
    )).toConversation(),
  );

  @override
  Future<void> delete(String id) =>
      apiCall(() => webServices.deleteConversation(id));
}

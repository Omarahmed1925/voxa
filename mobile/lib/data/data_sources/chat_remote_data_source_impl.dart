import 'package:voxa/data/api/api_call.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/chat_remote_data_source.dart';
import 'package:voxa/data/dto/chat_request_dto.dart';
import 'package:voxa/data/mappers/message_mapper.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/message_page.dart';

class ChatRemoteDataSourceImpl implements ChatRemoteDataSource {
  final WebServices webServices;

  ChatRemoteDataSourceImpl({required this.webServices});

  @override
  Future<MessagePage> messages(
    String conversationId, {
    String? before,
    required int size,
  }) => apiCall(
    () async => (await webServices.getMessages(
      conversationId,
      before: before,
      size: size,
    )).toMessagePage(),
  );

  @override
  Future<ChatExchange> send(String conversationId, String content) => apiCall(
    () async => (await webServices.chat(
      conversationId,
      ChatRequestDto(content: content),
    )).toChatExchange(),
  );
}

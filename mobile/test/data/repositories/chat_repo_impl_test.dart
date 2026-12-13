import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/auth_interceptor.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/chat_remote_data_source_impl.dart';
import 'package:voxa/data/repositories/chat_repo_impl.dart';
import 'package:voxa/domain/models/message.dart';

import '../../helpers/fakes.dart';

/// Spec 009 AC21: the chat repository over the real data source, Dio and
/// error mapping, down to a stub HTTP adapter.
(ChatRepoImpl, StubAdapter) _repo(ResponseBody Function(RequestOptions) h) {
  final adapter = StubAdapter(h);
  final dio = Dio(BaseOptions(baseUrl: 'http://backend.test'))
    ..httpClientAdapter = adapter
    ..interceptors.add(ErrorInterceptor());
  return (
    ChatRepoImpl(
      remoteDataSource: ChatRemoteDataSourceImpl(
        webServices: WebServices(dio: dio),
      ),
    ),
    adapter,
  );
}

const _conversationId = '6a1f0c4e-2b7d-4f3a-9c55-0e8d1b2a3c4d';

Map<String, dynamic> _message(
  String id,
  String role, {
  String content = 'Hello',
  String type = 'TEXT',
  String? imageUrl,
}) => {
  'id': id,
  'role': role,
  'type': type,
  'content': content,
  'imageUrl': ?imageUrl,
  'createdAt': '2026-12-07T10:00:00Z',
};

void main() {
  test(
    'messages: one page with auth, text and image messages mapped',
    () async {
      final (repo, adapter) = _repo(
        (_) => jsonResponse(200, {
          'items': [
            _message('m2', 'ASSISTANT', content: 'Hi there'),
            _message(
              'm1',
              'ASSISTANT',
              content: 'a fox',
              type: 'IMAGE',
              imageUrl: '/api/v1/images/0b1c2d3e-4f50-6172-8394-a5b6c7d8e9f0',
            ),
          ],
          'hasMore': true,
        }),
      );

      final page = await repo.messages(_conversationId, before: 'm9', size: 20);

      expect(page.hasMore, isTrue);
      expect(page.items.map((m) => m.id), ['m2', 'm1']);
      expect(page.items.first.role, MessageRole.assistant);
      expect(page.items.last.isImage, isTrue);
      final request = adapter.requests.single;
      expect(request.path, ApiEndpoints.messages(_conversationId));
      expect(request.queryParameters, containsPair('before', 'm9'));
      expect(request.extra[AuthInterceptor.requiresAuth], isTrue);
    },
  );

  test('send: POST /chat with the content, the exchange mapped', () async {
    final (repo, adapter) = _repo(
      (_) => jsonResponse(201, {
        'userMessage': _message('u1', 'USER', content: 'Plan my week'),
        'assistantMessage': _message('a1', 'ASSISTANT', content: 'Sure.'),
        'conversation': {
          'id': _conversationId,
          'title': 'Plan my week',
          'createdAt': '2026-12-07T10:00:00Z',
          'updatedAt': '2026-12-07T10:00:01Z',
        },
      }),
    );

    final exchange = await repo.send(_conversationId, 'Plan my week');

    expect(exchange.userMessage.content, 'Plan my week');
    expect(exchange.assistantMessage.content, 'Sure.');
    expect(exchange.conversation.title, 'Plan my week');
    final request = adapter.requests.single;
    expect(request.method, 'POST');
    expect(request.path, ApiEndpoints.chat(_conversationId));
    expect((request.data as Map)['content'], 'Plan my week');
  });

  test('send over the daily limit: a ServerException with the code, wait, '
      'reset and kind', () async {
    final (repo, _) = _repo(
      (_) => ResponseBody.fromString(
        '{"code":"DAILY_LIMIT_REACHED","message":"Daily limit reached.",'
        '"timestamp":"2026-12-07T10:00:00Z","retryAfterSeconds":3600,'
        '"resetsAt":"2026-12-08T00:00:00Z","kind":"CHAT"}',
        429,
        headers: {
          Headers.contentTypeHeader: [Headers.jsonContentType],
          'retry-after': ['3600'],
        },
      ),
    );

    await expectLater(
      repo.send(_conversationId, 'one more'),
      throwsA(
        isA<ServerException>()
            .having((e) => e.code, 'code', ApiErrorCodes.dailyLimitReached)
            .having((e) => e.retryAfterSeconds, 'retryAfter', 3600)
            .having((e) => e.resetsAt, 'resetsAt', DateTime.utc(2026, 12, 8))
            .having((e) => e.limitKind, 'kind', ApiErrorCodes.limitChat),
      ),
    );
  });

  test('an unknown conversation is CONVERSATION_NOT_FOUND', () async {
    final (repo, _) = _repo(
      (_) => jsonResponse(404, errorJson('CONVERSATION_NOT_FOUND')),
    );
    await expectLater(
      repo.messages(_conversationId, size: 20),
      throwsA(
        isA<ServerException>().having(
          (e) => e.code,
          'code',
          'CONVERSATION_NOT_FOUND',
        ),
      ),
    );
  });
}

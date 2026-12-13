import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/conversation_remote_data_source_impl.dart';
import 'package:voxa/data/repositories/conversation_repo_impl.dart';

import '../../helpers/fakes.dart';

/// Spec 009 AC21: the conversations repository over the real data source,
/// Dio and error mapping, down to a stub HTTP adapter.
(ConversationRepoImpl, StubAdapter) _repo(
  ResponseBody Function(RequestOptions) h,
) {
  final adapter = StubAdapter(h);
  final dio = Dio(BaseOptions(baseUrl: 'http://backend.test'))
    ..httpClientAdapter = adapter
    ..interceptors.add(ErrorInterceptor());
  return (
    ConversationRepoImpl(
      remoteDataSource: ConversationRemoteDataSourceImpl(
        webServices: WebServices(dio: dio),
      ),
    ),
    adapter,
  );
}

Map<String, dynamic> _item(String id, String title) => {
  'id': id,
  'title': title,
  'createdAt': '2026-12-06T10:00:00Z',
  'updatedAt': '2026-12-06T11:30:00Z',
};

void main() {
  test('list, create, rename and delete reach their endpoints', () async {
    final (repo, adapter) = _repo((options) {
      return switch (options.method) {
        'GET' => jsonResponse(200, {
          'items': [_item('a', 'First'), _item('b', 'Second')],
          'page': 0,
          'size': 20,
          'hasNext': true,
        }),
        'POST' => jsonResponse(201, _item('c', 'New chat')),
        'PATCH' => jsonResponse(200, _item('a', 'Renamed')),
        _ => ResponseBody.fromString('', 204),
      };
    });

    final page = await repo.list(page: 0, size: 20);
    expect(page.items.map((c) => c.title), ['First', 'Second']);
    expect(page.hasNext, isTrue);
    expect((await repo.create()).title, 'New chat');
    expect((await repo.rename('a', 'Renamed')).title, 'Renamed');
    await repo.delete('a');

    expect(adapter.requests.map((r) => '${r.method} ${r.path}'), [
      'GET ${ApiEndpoints.conversations}',
      'POST ${ApiEndpoints.conversations}',
      'PATCH ${ApiEndpoints.conversation('a')}',
      'DELETE ${ApiEndpoints.conversation('a')}',
    ]);
  });

  test('a conversation of another user looks unknown: 404 maps to '
      'CONVERSATION_NOT_FOUND', () async {
    final (repo, _) = _repo(
      (_) => jsonResponse(404, errorJson('CONVERSATION_NOT_FOUND')),
    );
    await expectLater(
      repo.rename('x', 'Title'),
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

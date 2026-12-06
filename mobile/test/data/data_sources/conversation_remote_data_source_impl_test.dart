import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/validation/conversation_rules.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/auth_interceptor.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/conversation_remote_data_source_impl.dart';
import 'package:voxa/data/repositories/conversation_repo_impl.dart';

import '../../helpers/fakes.dart';

(ConversationRemoteDataSourceImpl, StubAdapter) _dataSource(
  ResponseBody Function(RequestOptions) handler,
) {
  final adapter = StubAdapter(handler);
  final dio = Dio(BaseOptions(baseUrl: 'http://backend.test'))
    ..httpClientAdapter = adapter
    ..interceptors.add(ErrorInterceptor());
  return (
    ConversationRemoteDataSourceImpl(webServices: WebServices(dio: dio)),
    adapter,
  );
}

Map<String, dynamic> _item(String id, {String title = 'Trip ideas'}) => {
  'id': id,
  'title': title,
  'createdAt': '2026-12-06T10:00:00Z',
  'updatedAt': '2026-12-06T11:30:00.123456Z',
};

void main() {
  test('list asks for page and size with auth, and maps the page', () async {
    final (dataSource, adapter) = _dataSource(
      (_) => jsonResponse(200, {
        'items': [_item('a'), _item('b', title: 'Second')],
        'page': 2,
        'size': 20,
        'hasNext': true,
      }),
    );

    final page = await dataSource.list(
      page: 2,
      size: ConversationRules.pageSize,
    );

    final request = adapter.requests.single;
    expect(request.path, ApiEndpoints.conversations);
    expect(request.method, 'GET');
    expect(request.queryParameters, {'page': 2, 'size': 20});
    expect(request.extra[AuthInterceptor.requiresAuth], isTrue);
    expect(page.items.map((c) => c.id), ['a', 'b']);
    expect(
      page.items.first.updatedAt,
      DateTime.utc(2026, 12, 6, 11, 30, 0, 123, 456),
    );
    expect(page.page, 2);
    expect(page.hasNext, isTrue);
  });

  test('create sends no title by default; rename sends the title', () async {
    final (dataSource, adapter) = _dataSource(
      (options) => jsonResponse(
        options.method == 'POST' ? 201 : 200,
        _item('a', title: options.method == 'POST' ? 'New chat' : 'Renamed'),
      ),
    );

    final created = await dataSource.create();
    final renamed = await dataSource.rename('a', 'Renamed');

    expect(adapter.requests[0].method, 'POST');
    expect(adapter.requests[0].data, <String, dynamic>{});
    expect(created.title, 'New chat');
    expect(adapter.requests[1].method, 'PATCH');
    expect(adapter.requests[1].path, '${ApiEndpoints.conversations}/a');
    expect(adapter.requests[1].data, {'title': 'Renamed'});
    expect(renamed.title, 'Renamed');
    for (final request in adapter.requests) {
      expect(request.extra[AuthInterceptor.requiresAuth], isTrue);
    }
  });

  test('delete calls DELETE /conversations/{id} with auth', () async {
    final (dataSource, adapter) = _dataSource(
      (_) => ResponseBody.fromString('', 204),
    );

    await ConversationRepoImpl(remoteDataSource: dataSource).delete('a b');

    final request = adapter.requests.single;
    expect(request.method, 'DELETE');
    expect(request.path, '${ApiEndpoints.conversations}/a%20b');
    expect(request.extra[AuthInterceptor.requiresAuth], isTrue);
  });

  for (final (name, body) in <(String, Object)>[
    ('no items', {'page': 0, 'size': 20, 'hasNext': false}),
    (
      'an item without a title',
      {
        'items': [
          {
            'id': 'a',
            'createdAt': '2026-12-06T10:00:00Z',
            'updatedAt': '2026-12-06T10:00:00Z',
          },
        ],
        'page': 0,
        'size': 20,
        'hasNext': false,
      },
    ),
    (
      'a bad date',
      {
        'items': [
          {..._item('a'), 'updatedAt': 'yesterday'},
        ],
        'page': 0,
        'size': 20,
        'hasNext': false,
      },
    ),
    (
      'a list that is not JSON objects',
      {
        'items': ['a'],
        'page': 0,
        'size': 20,
        'hasNext': false,
      },
    ),
    ('no hasNext', {'items': <Object>[], 'page': 0, 'size': 20}),
    ('not an object', <Object>[]),
  ]) {
    test(
      'an invalid page ($name) is ServerException.invalidResponse',
      () async {
        final (dataSource, _) = _dataSource((_) => jsonResponse(200, body));

        await expectLater(
          dataSource.list(page: 0, size: 20),
          throwsA(
            isA<ServerException>()
                .having((e) => e.code, 'code', isNull)
                .having(
                  (e) => e.message,
                  'message',
                  const ServerException.invalidResponse().message,
                ),
          ),
        );
      },
    );
  }

  test('the invalid-response error never contains the title', () async {
    final (dataSource, _) = _dataSource(
      (_) => jsonResponse(200, {'id': 'a', 'title': 'SENTINEL-TITLE-9f3'}),
    );

    final error = await dataSource
        .rename('a', 'SENTINEL-TITLE-9f3')
        .then<Object>((_) => 'no error', onError: (Object e) => e);

    expect(error, isA<ServerException>());
    expect(error.toString(), isNot(contains('SENTINEL')));
  });

  test('404 maps to CONVERSATION_NOT_FOUND with the app text', () async {
    final (dataSource, _) = _dataSource(
      (_) => jsonResponse(404, errorJson('CONVERSATION_NOT_FOUND')),
    );

    await expectLater(
      dataSource.delete('gone'),
      throwsA(
        isA<ServerException>()
            .having((e) => e.statusCode, 'status', 404)
            .having((e) => e.code, 'code', 'CONVERSATION_NOT_FOUND')
            .having(
              (e) => e.message,
              'message',
              'This conversation no longer exists.',
            ),
      ),
    );
  });

  test('offline is a NetworkException', () async {
    final (dataSource, _) = _dataSource(
      (options) => throw DioException.connectionError(
        requestOptions: options,
        reason: 'offline',
      ),
    );

    await expectLater(
      dataSource.list(page: 0, size: 20),
      throwsA(isA<NetworkException>()),
    );
  });

  test(
    'title rules mirror the server: trim, 1..100 code points, no control',
    () {
      expect(ConversationRules.validateTitle('   '), "Title can't be empty");
      expect(ConversationRules.validateTitle(' ${'a' * 100} '), isNull);
      expect(ConversationRules.validateTitle('😀' * 100), isNull);
      expect(
        ConversationRules.validateTitle('😀' * 101),
        'Up to 100 characters',
      );
      expect(
        ConversationRules.validateTitle('line\nbreak'),
        "Title can't contain line breaks or tabs",
      );
      expect(ConversationRules.validateTitle('c1\u0085x'), isNotNull);
    },
  );
}

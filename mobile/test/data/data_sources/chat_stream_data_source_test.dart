import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/auth/session_events.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/dio_factory.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/chat_remote_data_source_impl.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';

import '../../helpers/fakes.dart';

const _conversation = 'c1';

Map<String, dynamic> _message(String id, String role, String content) => {
  'id': id,
  'role': role,
  'type': 'TEXT',
  'content': content,
  'createdAt': '2026-12-07T10:00:00Z',
};

String _doneJson() => jsonEncode({
  'userMessage': _message('u1', 'USER', 'Hi'),
  'assistantMessage': _message('a1', 'ASSISTANT', 'Hello there'),
  'conversation': {
    'id': _conversation,
    'title': 'Hi',
    'createdAt': '2026-12-07T10:00:00Z',
    'updatedAt': '2026-12-07T10:00:01Z',
  },
});

/// An SSE body delivered in the given byte chunks (to split lines and
/// multi-byte characters across chunks).
ResponseBody _sse(List<String> chunks, {Stream<Uint8List>? stream}) =>
    ResponseBody(
      stream ??
          Stream.fromIterable([
            for (final c in chunks) Uint8List.fromList(utf8.encode(c)),
          ]),
      200,
      headers: {
        Headers.contentTypeHeader: ['text/event-stream'],
      },
    );

/// A stream-type error status: the body is JSON, as the backend sends it.
ResponseBody _error(int status, Map<String, dynamic> body) => ResponseBody(
  Stream.value(Uint8List.fromList(utf8.encode(jsonEncode(body)))),
  status,
  headers: {
    Headers.contentTypeHeader: ['application/json'],
  },
);

class _Harness {
  _Harness(
    FutureOr<ResponseBody> Function(RequestOptions) main, {
    FutureOr<ResponseBody> Function(RequestOptions)? refresh,
    Duration idle = const Duration(seconds: 45),
  }) : storage = InMemoryTokenStorage(accessToken: 'A1', refreshToken: 'R1') {
    mainAdapter = StubAdapter(main);
    refreshAdapter = StubAdapter(
      refresh ?? (_) => jsonResponse(401, errorJson('TOKEN_INVALID')),
    );
    final refreshClient = DioFactory.createRefreshClient(
      baseUrl: 'http://backend.test',
      logPrint: logs.add,
    )..httpClientAdapter = refreshAdapter;
    final dio = DioFactory.create(
      baseUrl: 'http://backend.test',
      refreshClient: refreshClient,
      tokenStorage: storage,
      sessionEvents: events,
      logPrint: logs.add,
    )..httpClientAdapter = mainAdapter;
    events.sessionEnded.listen((_) => sessionEnded++);
    source = ChatRemoteDataSourceImpl(
      webServices: WebServices(dio: dio),
      streamIdleTimeout: idle,
    );
  }

  final InMemoryTokenStorage storage;
  final SessionEvents events = SessionEvents();
  final List<Object> logs = [];
  late final StubAdapter mainAdapter;
  late final StubAdapter refreshAdapter;
  late final ChatRemoteDataSourceImpl source;
  int sessionEnded = 0;

  Future<List<ChatStreamEvent>> run() =>
      source.stream(_conversation, 'Hi', clientMessageId: 'id-1').toList();
}

void main() {
  imageStreamTests();

  test(
    'deltas then done; request carries the client id and accepts SSE',
    () async {
      final h = _Harness(
        (_) => _sse([
          'event:delta\ndata:{"text":"Hel"}\n\n:keepalive\n\nevent:delta\n',
          'data:{"text":"lo"}\n\nevent:done\ndata:${_doneJson()}\n\n',
        ]),
      );

      final events = await h.run();

      expect(events.whereType<ChatStreamDelta>().map((e) => e.text), [
        'Hel',
        'lo',
      ]);
      final done = events.last as ChatStreamDone;
      expect(done.exchange.assistantMessage.id, 'a1');
      expect(events, hasLength(3));
      final request = h.mainAdapter.requests.single;
      expect(request.path, ApiEndpoints.assistStream(_conversation));
      expect(request.headers['Accept'], 'text/event-stream');
      expect(request.headers['Authorization'], 'Bearer A1');
      expect(request.data, {'content': 'Hi', 'clientMessageId': 'id-1'});
    },
  );

  test('error event: same code and text as the non-streamed error, with the '
      'retry hint', () async {
    final h = _Harness(
      (_) => _sse([
        'event:delta\ndata:{"text":"Part"}\n\n',
        'event:error\ndata:{"code":"AI_PROVIDER_BUSY","message":"x",'
            '"retryAfterSeconds":12}\n\n',
      ]),
    );

    final events = await h.run();

    expect(events.first, isA<ChatStreamDelta>());
    final error = (events.last as ChatStreamFailed).error as ServerException;
    expect(error.code, 'AI_PROVIDER_BUSY');
    expect(error.message, 'AI is busy, try again in a moment');
    expect(error.retryAfterSeconds, 12);
  });

  test('a stream that ends without done or error is a failure', () async {
    final h = _Harness((_) => _sse(['event:delta\ndata:{"text":"Half"}\n\n']));

    final events = await h.run();

    expect(events.last, isA<ChatStreamFailed>());
    expect(
      (events.last as ChatStreamFailed).error.message,
      ChatRemoteDataSourceImpl.interruptedMessage,
    );
  });

  test('a silent stream times out with a failure', () async {
    final h = _Harness(
      (_) => _sse(const [], stream: StreamController<Uint8List>().stream),
      idle: const Duration(milliseconds: 50),
    );

    final events = await h.run();

    expect(events.single, isA<ChatStreamFailed>());
    expect((events.single as ChatStreamFailed).error, isA<NetworkException>());
  });

  test(
    '404 before streaming: CONVERSATION_NOT_FOUND from the JSON body',
    () async {
      final h = _Harness(
        (_) => _error(404, errorJson('CONVERSATION_NOT_FOUND')),
      );

      final events = await h.run();

      final error =
          (events.single as ChatStreamFailed).error as ServerException;
      expect(error.code, 'CONVERSATION_NOT_FOUND');
      expect(error.statusCode, 404);
    },
  );

  test('503 before streaming carries the retry hint', () async {
    final h = _Harness(
      (_) => _error(503, {
        ...errorJson('AI_PROVIDER_BUSY'),
        'retryAfterSeconds': 5,
      }),
    );

    final error =
        ((await h.run()).single as ChatStreamFailed).error as ServerException;
    expect(error.code, 'AI_PROVIDER_BUSY');
    expect(error.retryAfterSeconds, 5);
  });

  test('401 TOKEN_EXPIRED on a stream request refreshes and replays once; '
      'the session survives', () async {
    final h = _Harness(
      (options) => options.headers['Authorization'] == 'Bearer A2'
          ? _sse(['event:done\ndata:${_doneJson()}\n\n'])
          : _error(401, errorJson('TOKEN_EXPIRED')),
      refresh: (_) =>
          jsonResponse(200, authJson(accessToken: 'A2', refreshToken: 'R2')),
    );

    final events = await h.run();

    expect(events.single, isA<ChatStreamDone>());
    expect(h.refreshAdapter.requests, hasLength(1));
    expect(h.mainAdapter.requests, hasLength(2));
    expect(h.sessionEnded, 0);
    expect(await h.storage.readAccessToken(), 'A2');
  });

  test('401 TOKEN_INVALID on a stream request ends the session', () async {
    final h = _Harness((_) => _error(401, errorJson('TOKEN_INVALID')));

    final events = await h.run();

    expect(events.single, isA<ChatStreamFailed>());
    expect(h.sessionEnded, 1);
    expect(h.refreshAdapter.requests, isEmpty);
  });

  test('cancelling the subscription aborts the open stream', () async {
    final body = StreamController<Uint8List>();
    var cancelled = false;
    body.onCancel = () => cancelled = true;
    final h = _Harness((_) => _sse(const [], stream: body.stream));
    final first = Completer<void>();
    final subscription = h.source
        .stream(_conversation, 'Hi', clientMessageId: 'id-1')
        .listen((_) {
          if (!first.isCompleted) first.complete();
        });
    body.add(
      Uint8List.fromList(utf8.encode('event:delta\ndata:{"text":"a"}\n\n')),
    );
    await first.future;

    await subscription.cancel();

    expect(cancelled, isTrue);
  });

  test('the log holds no reply text', () async {
    final h = _Harness(
      (_) => _sse([
        'event:delta\ndata:{"text":"SENTINEL-DELTA-71"}\n\n',
        'event:error\ndata:{"code":"AI_PROVIDER_ERROR","message":"m"}\n\n',
      ]),
    );
    final events = await h.run();
    for (final event in events) {
      h.logs.add('$event');
    }
    expect(h.logs.join('\n'), isNot(contains('SENTINEL-DELTA-71')));
  });
}

String _imageDoneJson({String? url}) => jsonEncode({
  'userMessage': _message('u1', 'USER', 'Draw a fox'),
  'assistantMessage': {
    'id': 'a1',
    'role': 'ASSISTANT',
    'type': 'IMAGE',
    'content': 'Draw a fox',
    'imageUrl': url ?? '/api/v1/images/00000000-0000-4000-8000-000000000001',
    'createdAt': '2026-12-07T10:00:00Z',
  },
  'conversation': {
    'id': _conversation,
    'title': 'Draw a fox',
    'createdAt': '2026-12-07T10:00:00Z',
    'updatedAt': '2026-12-07T10:00:01Z',
  },
});

void imageStreamTests() {
  test('image turn (spec 007): pending, heartbeats, then done with the '
      'IMAGE message', () async {
    final h = _Harness(
      (_) => _sse([
        'event:pending\ndata:{"type":"IMAGE"}\n\n',
        ':keepalive\n\n:keepalive\n\n',
        'event:done\ndata:${_imageDoneJson()}\n\n',
      ]),
    );

    final events = await h.run();

    expect(events, hasLength(2));
    expect(events.first, isA<ChatStreamImagePending>());
    final reply = (events.last as ChatStreamDone).exchange.assistantMessage;
    expect(reply.isImage, isTrue);
    expect(
      reply.imageUrl,
      '/api/v1/images/00000000-0000-4000-8000-000000000001',
    );
    expect(reply.content, 'Draw a fox');
    expect(h.logs.join('\n'), isNot(contains('Draw a fox')));
  });

  test('an unknown pending type is ignored', () async {
    final h = _Harness(
      (_) => _sse([
        'event:pending\ndata:{"type":"VIDEO"}\n\n',
        'event:done\ndata:${_doneJson()}\n\n',
      ]),
    );
    final events = await h.run();
    expect(events.single, isA<ChatStreamDone>());
  });

  test('an IMAGE message pointing elsewhere is an invalid response', () async {
    final h = _Harness(
      (_) => _sse([
        'event:done\ndata:${_imageDoneJson(url: 'https://elsewhere.test/x.png')}\n\n',
      ]),
    );
    final events = await h.run();
    final failed = events.single as ChatStreamFailed;
    expect(failed.error, isA<ServerException>());
  });
}

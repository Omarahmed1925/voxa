import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/data/api/sse_parser.dart';
import 'package:voxa/data/api/stream_error_body_interceptor.dart';

Future<List<SseEvent>> _parse(List<List<int>> chunks) =>
    const SseParser().bind(Stream.fromIterable(chunks)).toList();

List<int> _b(String s) => utf8.encode(s);

void main() {
  group('SseParser', () {
    test('events, a heartbeat comment, one leading space dropped', () async {
      final events = await _parse([
        _b('event: delta\ndata: {"text":"a"}\n\n:keepalive\n\n'),
        _b('event:done\ndata:{}\n\n'),
      ]);
      expect(events.map((e) => e.event), ['delta', 'done']);
      expect(events.first.data, '{"text":"a"}');
    });

    test('lines and fields split across chunks', () async {
      final events = await _parse([
        _b('eve'),
        _b('nt:del'),
        _b('ta\nda'),
        _b('ta:{"text":"x"}\n'),
        _b('\n'),
      ]);
      expect(events.single.event, 'delta');
      expect(events.single.data, '{"text":"x"}');
    });

    test('CRLF and CR line ends, also a CRLF split between chunks', () async {
      final events = await _parse([
        _b('event:a\r\ndata:1\r'),
        _b('\n\r\nevent:b\rdata:2\r\r'),
      ]);
      expect(events.map((e) => '${e.event}=${e.data}'), ['a=1', 'b=2']);
    });

    test(
      'several data lines join with LF; no event name is "message"',
      () async {
        final events = await _parse([_b('data:one\ndata: two\n\n')]);
        expect(events.single.event, 'message');
        expect(events.single.data, 'one\ntwo');
      },
    );

    test('a multi-byte character split between chunks stays whole', () async {
      final bytes = _b('data:{"text":"héllo 👋"}\n\n');
      final cut = bytes.indexOf(0xF0) + 2; // inside the 4-byte emoji
      final events = await _parse([bytes.sublist(0, cut), bytes.sublist(cut)]);
      expect(events.single.data, '{"text":"héllo 👋"}');
    });

    test('an unterminated event at the end and an event without data are '
        'dropped; unknown fields ignored', () async {
      final events = await _parse([
        _b('event:lonely\n\nid:7\nretry:10\ndata:kept\n\nevent:cut\ndata:x'),
      ]);
      expect(events.single.data, 'kept');
    });

    test('toString holds no data', () {
      expect(
        '${const SseEvent(event: 'delta', data: 'SECRET')}',
        isNot(contains('SECRET')),
      );
    });
  });

  group('StreamErrorBodyInterceptor body read', () {
    Future<Object?> decode(Stream<Uint8List> s) =>
        StreamErrorBodyInterceptor.decodeForTest(s);

    test('JSON body decoded', () async {
      expect(
        await decode(Stream.value(Uint8List.fromList(_b('{"code":"X"}')))),
        {'code': 'X'},
      );
    });

    test('not JSON or over the size cap: null', () async {
      expect(
        await decode(Stream.value(Uint8List.fromList(_b('<html>')))),
        isNull,
      );
      final big = Uint8List(StreamErrorBodyInterceptor.maxBytes + 1);
      expect(await decode(Stream.value(big)), isNull);
    });

    testWidgets('a body that never ends gives up after the read timeout', (
      tester,
    ) async {
      Object? result = 'pending';
      var cancelled = false;
      final body = StreamController<Uint8List>(
        onCancel: () => cancelled = true,
      );
      unawaited(decode(body.stream).then((v) => result = v));
      body.add(Uint8List.fromList(_b('{"code"')));
      await tester.pump(
        StreamErrorBodyInterceptor.readTimeout - const Duration(seconds: 1),
      );
      expect(result, 'pending');
      await tester.pump(const Duration(seconds: 2));
      expect(result, isNull);
      expect(cancelled, isTrue);
    });
  });
}

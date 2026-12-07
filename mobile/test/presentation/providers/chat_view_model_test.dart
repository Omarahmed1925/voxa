import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/message_page.dart';
import 'package:voxa/presentation/providers/chat_view_model.dart';

import '../../helpers/chat_fakes.dart';

const _busy = ServerException(
  message: 'AI is busy, try again in a moment',
  statusCode: 503,
  code: ApiErrorCodes.aiProviderBusy,
);

void main() {
  late FakeChatRemoteDataSource remote;
  late ProviderContainer container;
  final provider = chatViewModelProvider('c1');

  Future<ChatState> load([List<int>? _]) async {
    container = ProviderContainer(
      overrides: [chatRemoteDataSourceProvider.overrideWithValue(remote)],
    );
    addTearDown(container.dispose);
    container.listen(provider, (_, _) {});
    return container.read(provider.future);
  }

  ChatViewModel vm() => container.read(provider.notifier);
  ChatState state() => container.read(provider).requireValue;

  test('loads the newest page, chronological', () async {
    remote = FakeChatRemoteDataSource(sampleMessages(40));
    final s = await load();
    expect(s.messages.first.id, 'm10');
    expect(s.messages.last.id, 'm39');
    expect(s.hasMore, isTrue);
  });

  test(
    'optimistic send: pending at once, replaced by server messages',
    () async {
      remote = FakeChatRemoteDataSource();
      await load();
      final gate = Completer<ChatExchange>();
      remote.onSend = (c) => gate.future;

      final sending = vm().send('  Hello  ');
      expect(state().pending.single.content, 'Hello');
      expect(state().awaitingReply, isTrue);
      // One in flight per conversation.
      expect(await vm().send('Again'), isFalse);

      gate.complete(remote.exchange('Hello'));
      await sending;
      expect(state().pending, isEmpty);
      expect(state().messages.map((m) => m.id), ['u0', 'a0']);
      expect(remote.sent, ['Hello']);
    },
  );

  test('blank or too long text is not sent', () async {
    remote = FakeChatRemoteDataSource();
    await load();
    expect(await vm().send('   '), isFalse);
    expect(await vm().send('x' * 4001), isFalse);
    expect(remote.sent, isEmpty);
  });

  test('failure marks the bubble; retry resends the same text once', () async {
    remote = FakeChatRemoteDataSource();
    await load();
    remote.onSend = (_) async => throw _busy;

    await vm().send('Hello');
    final failed = state().pending.single;
    expect(failed.failure, 'AI is busy, try again in a moment');
    expect(state().awaitingReply, isFalse);

    remote.onSend = null;
    await vm().retrySend(failed.localId);
    expect(state().pending, isEmpty);
    expect(state().messages.where((m) => m.content == 'Hello'), hasLength(1));
    expect(remote.sent, ['Hello', 'Hello']);
  });

  test('discard drops a failed message', () async {
    remote = FakeChatRemoteDataSource();
    await load();
    remote.onSend = (_) async => throw _busy;
    await vm().send('Hello');
    vm().discard(state().pending.single.localId);
    expect(state().isEmpty, isTrue);
  });

  test('loadOlder pages with before = oldest id, no duplicates', () async {
    remote = FakeChatRemoteDataSource(sampleMessages(70));
    await load();
    await vm().loadOlder();
    expect(remote.pageCalls, [null, 'm40']);
    expect(state().messages.first.id, 'm10');
    await vm().loadOlder();
    expect(state().messages.first.id, 'm0');
    expect(state().hasMore, isFalse);
    expect(state().messages.map((m) => m.id).toSet(), hasLength(70));
    await vm().loadOlder();
    expect(remote.pageCalls, hasLength(3));
  });

  test('a failed older page pauses until retryLoadOlder', () async {
    remote = FakeChatRemoteDataSource(sampleMessages(40));
    await load();
    remote.onPage = (_) async => throw const NetworkException(message: 'x');
    await vm().loadOlder();
    expect(state().loadOlder, LoadMoreStatus.error);
    await vm().loadOlder();
    expect(remote.pageCalls, hasLength(2));
    remote.onPage = null;
    await vm().retryLoadOlder();
    expect(state().loadOlder, LoadMoreStatus.idle);
    expect(state().messages, hasLength(40));
  });

  test('CONVERSATION_NOT_FOUND marks the chat gone', () async {
    remote = FakeChatRemoteDataSource();
    remote.onPage = (_) async => throw const ServerException(
      message: 'gone',
      statusCode: 404,
      code: ApiErrorCodes.conversationNotFound,
    );
    container = ProviderContainer(
      overrides: [chatRemoteDataSourceProvider.overrideWithValue(remote)],
    );
    addTearDown(container.dispose);
    container.listen(provider, (_, _) {});
    expect((await container.read(provider.future)).gone, isTrue);
    await vm().retry();
    expect(state().gone, isTrue);
  });

  test('pages that arrive are MessagePage', () {
    expect(const MessagePage(items: [], hasMore: false).hasMore, isFalse);
  });

  group('streamed replies (spec 006)', () {
    /// A stream the test drives event by event.
    late StreamController<ChatStreamEvent> wire;

    Future<void> flush() async {
      for (var i = 0; i < 5; i++) {
        await Future<void>.delayed(Duration.zero);
      }
    }

    Future<void> streamed() async {
      remote = FakeChatRemoteDataSource();
      await load();
      remote.onStream = (_, _) {
        wire = StreamController<ChatStreamEvent>();
        return wire.stream;
      };
    }

    test('deltas grow the live text; one state change; done swaps in the '
        'server messages', () async {
      await streamed();
      final states = <ChatState?>[];
      container.listen(provider, (_, n) => states.add(n.value));
      final sending = vm().send('Hi');
      await flush();
      expect(state().pending.single.phase, PendingPhase.sending);
      for (final t in ['Hel', 'lo', ' there']) {
        wire.add(ChatStreamDelta(t));
        await flush();
      }
      expect(vm().replyText.value, 'Hello there');
      expect(state().pending.single.phase, PendingPhase.streaming);
      expect(state().entries.last, isA<ReplyEntry>());
      // Pending added, then streaming: deltas themselves change no state.
      expect(states, hasLength(2));

      wire.add(ChatStreamDone(remote.exchange('Hi')));
      await sending;
      expect(state().pending, isEmpty);
      expect(state().messages.map((m) => m.id), ['u0', 'a0']);
      expect(vm().replyText.value, isEmpty);
    });

    test('error mid-stream keeps the partial, unsaved; Retry reuses the '
        'clientMessageId and replaces the partial', () async {
      await streamed();
      final sending = vm().send('Hi');
      await flush();
      wire
        ..add(const ChatStreamDelta('Partial'))
        ..add(const ChatStreamFailed(NetworkException(message: 'cut')));
      await sending;
      final failed = state().pending.single;
      expect(failed.failed, isTrue);
      expect(failed.partialReply, 'Partial');
      expect(state().messages, isEmpty, reason: 'nothing shown as saved');

      final retry = vm().retrySend(failed.localId);
      await flush();
      expect(remote.clientIds, hasLength(2));
      expect(remote.clientIds.toSet(), hasLength(1));
      expect(remote.sent, ['Hi', 'Hi']);
      expect(state().pending.single.partialReply, isNull);
      wire.add(ChatStreamDone(remote.exchange('Hi')));
      await retry;
      expect(state().pending, isEmpty);
    });

    test('each new send gets a fresh clientMessageId', () async {
      remote = FakeChatRemoteDataSource();
      await load();
      await vm().send('One');
      await vm().send('Two');
      expect(remote.clientIds.toSet(), hasLength(2));
      expect(
        remote.clientIds.first,
        matches(RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab]')),
      );
    });

    test('BUSY keeps the server hint for the countdown', () async {
      await streamed();
      final sending = vm().send('Hi');
      await flush();
      wire.add(
        const ChatStreamFailed(
          ServerException(
            message: 'busy',
            code: ApiErrorCodes.aiProviderBusy,
            retryAfterSeconds: 12,
          ),
        ),
      );
      await sending;
      expect(state().pending.single.retryAfterSeconds, 12);
      expect(state().pending.single.partialReply, isNull);
    });

    test('dispose cancels the open stream', () async {
      await streamed();
      unawaited(vm().send('Hi'));
      await flush();
      wire.add(const ChatStreamDelta('a'));
      await flush();
      expect(remote.openStreams, 1);
      container.dispose();
      await flush();
      expect(remote.cancelledStreams, 1);
      expect(remote.openStreams, 0);
    });
  });
}

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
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
}

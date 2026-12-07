import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/di/providers.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/conversation_page.dart';
import 'package:voxa/presentation/providers/conversations_view_model.dart';

import '../../helpers/fakes.dart';

const _offline = NetworkException(message: 'offline');

void main() {
  late FakeConversationRemoteDataSource remote;
  late ProviderContainer container;

  ProviderContainer makeContainer() {
    final c = ProviderContainer(
      overrides: [
        conversationRemoteDataSourceProvider.overrideWithValue(remote),
      ],
    );
    addTearDown(c.dispose);
    // Keep the auto-dispose provider alive for the whole test.
    c.listen(conversationsViewModelProvider, (_, _) {});
    return c;
  }

  ConversationsViewModel vm() =>
      container.read(conversationsViewModelProvider.notifier);
  ConversationsState current() =>
      container.read(conversationsViewModelProvider).requireValue;
  List<String> ids() => [for (final c in current().items) c.id];

  setUp(() {
    remote = FakeConversationRemoteDataSource(sampleConversations(45));
    container = makeContainer();
  });

  test('loads the first page of 20', () async {
    await container.read(conversationsViewModelProvider.future);

    expect(current().items, hasLength(20));
    expect(current().hasNext, isTrue);
    expect(current().nextPage, 1);
    expect(remote.listCalls, [0]);
  });

  test('appends pages without duplicates, until the end', () async {
    await container.read(conversationsViewModelProvider.future);
    // Pages shift: a row of page 0 shows up again on page 1.
    final shifted = remote.pageOf(1, 20);
    remote.onList = (page, size) async => ConversationPage(
      items: [current().items.last, ...shifted.items],
      page: page,
      size: size,
      hasNext: shifted.hasNext,
    );

    await vm().loadMore();

    expect(ids(), hasLength(40));
    expect(ids().toSet(), hasLength(40));
    remote.onList = null;
    await vm().loadMore();
    expect(ids(), hasLength(45));
    expect(current().hasNext, isFalse);
    expect(current().pagedThrough, isTrue);

    await vm().loadMore(); // at the end: no request
    expect(remote.listCalls, [0, 1, 2]);
  });

  test('never sends a second page request while one is in flight', () async {
    await container.read(conversationsViewModelProvider.future);
    final gate = Completer<ConversationPage>();
    remote.onList = (_, _) => gate.future;

    final first = vm().loadMore();
    expect(current().loadMore, LoadMoreStatus.loading);
    await vm().loadMore();
    await vm().loadMore();
    gate.complete(remote.pageOf(1, 20));
    await first;

    expect(remote.listCalls, [0, 1]);
  });

  test('a failed page keeps the rows and pauses until retry', () async {
    await container.read(conversationsViewModelProvider.future);
    remote.onList = (_, _) async => throw _offline;

    await vm().loadMore();
    expect(current().loadMore, LoadMoreStatus.error);
    expect(current().items, hasLength(20));

    await vm().loadMore(); // paused
    expect(remote.listCalls, [0, 1]);

    remote.onList = null;
    await vm().retryLoadMore();
    expect(current().loadMore, LoadMoreStatus.idle);
    expect(current().items, hasLength(40));
  });

  test('first-page failure is an error state; retry recovers', () async {
    remote.onList = (_, _) async => throw _offline;
    container = makeContainer();
    await expectLater(
      container.read(conversationsViewModelProvider.future),
      throwsA(isA<NetworkException>()),
    );
    expect(container.read(conversationsViewModelProvider).hasError, isTrue);

    remote.onList = null;
    await vm().retry();
    expect(current().items, hasLength(20));
  });

  test('a failed refresh keeps the rows and reports false', () async {
    await container.read(conversationsViewModelProvider.future);
    remote.onList = (_, _) async => throw _offline;

    expect(await vm().refresh(), isFalse);
    expect(current().items, hasLength(20));
  });

  test('create puts the new row on top; a second tap is skipped', () async {
    await container.read(conversationsViewModelProvider.future);
    final gate = Completer<Conversation>();
    remote.onCreate = () => gate.future;

    final first = vm().create();
    expect(current().creating, isTrue);
    expect(await vm().create(), isA<MutationSkipped>());
    final created = Conversation(
      id: 'fresh',
      title: 'New chat',
      createdAt: testNow,
      updatedAt: testNow,
    );
    gate.complete(created);

    expect(await first, isA<MutationDone>());
    expect(ids().first, 'fresh');
    expect(current().creating, isFalse);
    expect(remote.createCalls, 1);
  });

  test('rename is optimistic and rolls back on failure', () async {
    await container.read(conversationsViewModelProvider.future);
    final gate = Completer<Conversation>();
    remote.onRename = (_, _) => gate.future;

    final pending = vm().rename('conv-3', '  Trip ideas ');
    expect(current().items[3].title, 'Trip ideas');
    gate.completeError(_offline);

    expect(await pending, isA<MutationFailed>());
    expect(current().items[3].title, 'Chat 3');
    expect(remote.renameCalls.single, ('conv-3', 'Trip ideas'));
  });

  test('a successful rename moves the row to the top', () async {
    await container.read(conversationsViewModelProvider.future);

    expect(await vm().rename('conv-3', 'Trip ideas'), isA<MutationDone>());
    expect(current().items.first.title, 'Trip ideas');
    expect(ids().where((id) => id == 'conv-3'), hasLength(1));
  });

  test('a server 400 on rename is a field error; the row rolls back', () async {
    await container.read(conversationsViewModelProvider.future);
    remote.onRename = (_, _) async => throw const ServerException(
      message: 'bad',
      statusCode: 400,
      code: 'VALIDATION_ERROR',
    );

    final result = await vm().rename('conv-1', 'Fine locally');

    expect(result, isA<MutationInvalid>());
    expect(current().items[1].title, 'Chat 1');
  });

  test('delete restores the row at its place on failure', () async {
    await container.read(conversationsViewModelProvider.future);
    final gate = Completer<void>();
    remote.onDelete = (_) => gate.future;

    final pending = vm().delete('conv-2');
    expect(ids(), isNot(contains('conv-2')));
    gate.completeError(_offline);

    expect(await pending, isA<MutationFailed>());
    expect(ids()[2], 'conv-2');
  });

  test('404 on rename or delete means "already gone": the row goes', () async {
    await container.read(conversationsViewModelProvider.future);
    remote.items.removeWhere((c) => c.id == 'conv-4' || c.id == 'conv-5');

    expect(await vm().rename('conv-4', 'New name'), isA<MutationGone>());
    expect(await vm().delete('conv-5'), isA<MutationGone>());
    expect(ids(), isNot(contains('conv-4')));
    expect(ids(), isNot(contains('conv-5')));
  });

  test('a page that arrives after a refresh started is dropped', () async {
    await container.read(conversationsViewModelProvider.future);
    final gate = Completer<ConversationPage>();
    remote.onList = (page, size) =>
        page == 1 ? gate.future : Future.value(remote.pageOf(page, size));

    final loading = vm().loadMore();
    await vm().refresh();
    gate.complete(remote.pageOf(1, 20));
    await loading;

    expect(current().items, hasLength(20));
  });
}

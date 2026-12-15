import 'dart:async';

import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/data_sources/chat_remote_data_source.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/message.dart';
import 'package:voxa/domain/models/message_page.dart';

final DateTime chatT0 = DateTime.utc(2026, 12, 7, 10);

/// [count] alternating messages, chronological (m0 is the oldest, a user).
List<Message> sampleMessages(int count, {String prefix = 'm'}) => [
  for (var i = 0; i < count; i++)
    Message(
      id: '$prefix$i',
      role: i.isEven ? MessageRole.user : MessageRole.assistant,
      content: 'Message $i',
      createdAt: chatT0.add(Duration(seconds: i)),
    ),
];

/// In-memory chat API: keyset pages like the server, hooks for failures.
class FakeChatRemoteDataSource implements ChatRemoteDataSource {
  FakeChatRemoteDataSource([List<Message>? stored]) : stored = [...?stored];

  /// Chronological, like the server's table.
  final List<Message> stored;
  final List<String?> pageCalls = [];
  final List<String> sent = [];
  Future<MessagePage> Function(String? before)? onPage;
  Future<ChatExchange> Function(String content)? onSend;

  /// The `clientMessageId` of every streamed send, in order.
  final List<String> clientIds = [];

  /// Full control of a streamed reply. Without it, [stream] answers like
  /// [send] (and honours [onSend]): one delta with the reply, then done; an
  /// [AppException] becomes the failed event.
  Stream<ChatStreamEvent> Function(String content, String clientMessageId)?
  onStream;

  /// How many streams are listened to and not yet cancelled or finished.
  int openStreams = 0;
  int cancelledStreams = 0;
  int _ids = 0;

  @override
  Future<MessagePage> messages(
    String conversationId, {
    String? before,
    required int size,
  }) {
    pageCalls.add(before);
    final hook = onPage;
    if (hook != null) return hook(before);
    final end = before == null
        ? stored.length
        : stored.indexWhere((m) => m.id == before);
    final start = (end - size).clamp(0, stored.length);
    return Future.value(
      MessagePage(items: stored.sublist(start, end), hasMore: start > 0),
    );
  }

  @override
  Future<ChatExchange> send(String conversationId, String content) async {
    sent.add(content);
    final hook = onSend;
    if (hook != null) return hook(content);
    return exchange(content);
  }

  @override
  Stream<ChatStreamEvent> stream(
    String conversationId,
    String content, {
    required String clientMessageId,
  }) {
    sent.add(content);
    clientIds.add(clientMessageId);
    final source = onStream?.call(content, clientMessageId) ?? _bridge(content);
    late final StreamController<ChatStreamEvent> controller;
    StreamSubscription<ChatStreamEvent>? inner;
    controller = StreamController<ChatStreamEvent>(
      onListen: () {
        openStreams++;
        inner = source.listen(
          controller.add,
          onError: controller.addError,
          onDone: () {
            openStreams--;
            unawaited(controller.close());
          },
        );
      },
      onCancel: () async {
        if (!controller.isClosed) {
          openStreams--;
          cancelledStreams++;
        }
        await inner?.cancel();
      },
    );
    return controller.stream;
  }

  Stream<ChatStreamEvent> _bridge(String content) async* {
    final ChatExchange result;
    try {
      final hook = onSend;
      result = hook != null ? await hook(content) : exchange(content);
    } on AppException catch (e) {
      yield ChatStreamFailed(e);
      return;
    }
    yield ChatStreamDelta(result.assistantMessage.content);
    yield ChatStreamDone(result);
  }

  /// Stores [content] and its reply ([reply], or "Reply to ...").
  ChatExchange exchange(String content, {String? reply}) {
    final answer = reply ?? 'Reply to $content';
    final n = _ids++;
    final user = Message(
      id: 'u$n',
      role: MessageRole.user,
      content: content,
      createdAt: chatT0.add(Duration(hours: 1, seconds: n * 2)),
    );
    final assistant = Message(
      id: 'a$n',
      role: MessageRole.assistant,
      content: answer,
      createdAt: chatT0.add(Duration(hours: 1, seconds: n * 2 + 1)),
    );
    stored.addAll([user, assistant]);
    return ChatExchange(
      userMessage: user,
      assistantMessage: assistant,
      conversation: Conversation(
        id: 'c1',
        title: content,
        createdAt: chatT0,
        updatedAt: assistant.createdAt,
      ),
    );
  }
}

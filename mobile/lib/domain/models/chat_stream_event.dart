import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/domain/models/chat_exchange.dart';

/// One event of a streamed reply. A stream yields any number of
/// [ChatStreamDelta]s (or one [ChatStreamImagePending] for an image answer),
/// then exactly one [ChatStreamDone] or [ChatStreamFailed], then ends. It
/// never throws.
sealed class ChatStreamEvent {
  const ChatStreamEvent();
}

/// The next piece of the reply (never empty). Not stored yet.
class ChatStreamDelta extends ChatStreamEvent {
  const ChatStreamDelta(this.text);

  /// User data (the AI reply): never logged.
  final String text;

  @override
  String toString() => 'ChatStreamDelta(****)';
}

/// The assistant is creating an image (no deltas follow; `done` carries the
/// image message). Sent only when image generation is on.
class ChatStreamImagePending extends ChatStreamEvent {
  const ChatStreamImagePending();

  @override
  String toString() => 'ChatStreamImagePending()';
}

/// Both messages are stored; [exchange] holds them with their server ids.
class ChatStreamDone extends ChatStreamEvent {
  const ChatStreamDone(this.exchange);

  final ChatExchange exchange;

  @override
  String toString() => 'ChatStreamDone()';
}

/// The turn failed and nothing was stored: before the stream (HTTP error,
/// offline), from the server's `error` event, or because the stream broke.
class ChatStreamFailed extends ChatStreamEvent {
  const ChatStreamFailed(this.error);

  final AppException error;

  @override
  String toString() => 'ChatStreamFailed($error)';
}

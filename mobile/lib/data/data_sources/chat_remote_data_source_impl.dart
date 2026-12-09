import 'dart:async';
import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/error/error_reporting.dart';
import 'package:voxa/data/api/api_call.dart';
import 'package:voxa/data/api/error_interceptor.dart';
import 'package:voxa/data/api/sse_parser.dart';
import 'package:voxa/data/api/web_services.dart';
import 'package:voxa/data/data_sources/chat_remote_data_source.dart';
import 'package:voxa/data/dto/chat_request_dto.dart';
import 'package:voxa/data/dto/chat_response_dto.dart';
import 'package:voxa/data/mappers/message_mapper.dart';
import 'package:voxa/domain/models/chat_exchange.dart';
import 'package:voxa/domain/models/chat_stream_event.dart';
import 'package:voxa/domain/models/message_page.dart';

class ChatRemoteDataSourceImpl implements ChatRemoteDataSource {
  final WebServices webServices;

  /// The longest silence on an open stream. The server sends a heartbeat
  /// every 15 s, so this only fires when the connection is really stuck.
  final Duration streamIdleTimeout;

  ChatRemoteDataSourceImpl({
    required this.webServices,
    this.streamIdleTimeout = defaultStreamIdleTimeout,
  });

  static const Duration defaultStreamIdleTimeout = Duration(seconds: 45);

  /// The stream ended without `done` or `error` (connection dropped).
  static const String interruptedMessage =
      'The connection was lost before the reply finished. Please try again.';

  @override
  Future<MessagePage> messages(
    String conversationId, {
    String? before,
    required int size,
  }) => apiCall(
    () async => (await webServices.getMessages(
      conversationId,
      before: before,
      size: size,
    )).toMessagePage(),
  );

  @override
  Future<ChatExchange> send(String conversationId, String content) => apiCall(
    () async => (await webServices.chat(
      conversationId,
      ChatRequestDto(content: content),
    )).toChatExchange(),
  );

  @override
  Stream<ChatStreamEvent> stream(
    String conversationId,
    String content, {
    required String clientMessageId,
  }) {
    final cancelToken = CancelToken();
    StreamSubscription<ChatStreamEvent>? events;
    late final StreamController<ChatStreamEvent> controller;
    controller = StreamController<ChatStreamEvent>(
      onListen: () {
        events =
            _events(
              conversationId,
              ChatRequestDto(
                content: content,
                clientMessageId: clientMessageId,
              ),
              cancelToken,
            ).listen(
              (event) {
                controller.add(event);
                // A terminal event ends the stream now; the body's own
                // cleanup (closing the response) finishes in the background.
                if (event is ChatStreamDone || event is ChatStreamFailed) {
                  unawaited(events?.cancel());
                  unawaited(controller.close());
                }
              },
              onError: controller.addError,
              onDone: controller.close,
            );
      },
      // Leaving the screen: abort the request or close the open stream; the
      // server notices on its next write and cancels the AI call (a text
      // reply). An image being created is still stored, and shows in the
      // message list on return (spec 007 AC28).
      onCancel: () async {
        cancelToken.cancel();
        await events?.cancel();
      },
    );
    return controller.stream;
  }

  Stream<ChatStreamEvent> _events(
    String conversationId,
    ChatRequestDto request,
    CancelToken cancelToken,
  ) async* {
    final ResponseBody body;
    try {
      body = await webServices.assistStream(
        conversationId,
        request,
        cancelToken: cancelToken,
      );
    } on DioException catch (e) {
      final error = e.error;
      yield ChatStreamFailed(
        error is AppException ? error : ErrorInterceptor.map(e),
      );
      return;
    } on AppException catch (e) {
      yield ChatStreamFailed(e);
      return;
    }
    try {
      final sse = const SseParser().bind(
        body.stream.timeout(streamIdleTimeout),
      );
      await for (final event in sse) {
        switch (event.event) {
          case 'delta':
            final text = _json(event.data)['text'];
            if (text is String && text.isNotEmpty) {
              yield ChatStreamDelta(text);
            }
          case 'pending':
            // An image is being created; the type is the only data.
            if (_json(event.data)['type'] == 'IMAGE') {
              yield const ChatStreamImagePending();
            }
          case 'done':
            yield ChatStreamDone(
              ChatResponseDto.fromJson(_json(event.data)).toChatExchange(),
            );
            return;
          case 'error':
            yield ChatStreamFailed(_streamError(_json(event.data)));
            return;
          default:
          // Unknown event names are ignored (forward compatible).
        }
      }
      yield const ChatStreamFailed(
        NetworkException(message: interruptedMessage),
      );
    } on TimeoutException {
      yield const ChatStreamFailed(
        NetworkException(message: ErrorInterceptor.timeoutMessage),
      );
    } on AppException catch (e) {
      yield ChatStreamFailed(e);
    } on Object catch (e) {
      // Socket closed, aborted, undecodable bytes: the turn did not finish.
      ErrorReporting.genericFallback('chat stream body', e);
      yield const ChatStreamFailed(
        NetworkException(message: interruptedMessage),
      );
    }
  }

  static Map<String, dynamic> _json(String data) {
    try {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) return decoded;
    } on FormatException {
      // fall through
    }
    throw const ServerException.invalidResponse();
  }

  /// The `error` event: the same codes and texts as the non-streamed errors.
  static ServerException _streamError(Map<String, dynamic> data) {
    final code = ErrorInterceptor.errorCode(data);
    return ServerException(
      message:
          ApiErrorCodes.friendlyMessage(code) ??
          ErrorInterceptor.backendMessage(data) ??
          ErrorInterceptor.genericServerMessage,
      code: code,
      retryAfterSeconds: ErrorInterceptor.retryAfterSeconds(data, code: code),
      resetsAt: ErrorInterceptor.resetsAt(data),
      limitKind: ErrorInterceptor.limitKind(data),
    );
  }
}

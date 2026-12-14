import 'package:dio/dio.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/data/api/api_endpoints.dart';
import 'package:voxa/data/api/auth_interceptor.dart';
import 'package:voxa/data/dto/auth_response_dto.dart';
import 'package:voxa/data/dto/chat_request_dto.dart';
import 'package:voxa/data/dto/chat_response_dto.dart';
import 'package:voxa/data/dto/conversation_dto.dart';
import 'package:voxa/data/dto/conversation_page_dto.dart';
import 'package:voxa/data/dto/create_conversation_request_dto.dart';
import 'package:voxa/data/dto/delete_account_request_dto.dart';
import 'package:voxa/data/dto/health_response_dto.dart';
import 'package:voxa/data/dto/image_page_dto.dart';
import 'package:voxa/data/dto/login_request_dto.dart';
import 'package:voxa/data/dto/message_page_dto.dart';
import 'package:voxa/data/dto/refresh_token_request_dto.dart';
import 'package:voxa/data/dto/register_request_dto.dart';
import 'package:voxa/data/dto/rename_conversation_request_dto.dart';
import 'package:voxa/data/dto/report_request_dto.dart';
import 'package:voxa/data/dto/usage_dto.dart';
import 'package:voxa/data/dto/user_dto.dart';

/// Thin hand-written wrapper over [Dio]: one method per endpoint, DTOs only.
/// Protected endpoints are marked with [AuthInterceptor.requiresAuth]; tokens
/// are never passed as parameters.
class WebServices {
  final Dio dio;

  WebServices({required this.dio});

  /// A fresh [Options] per call: the interceptor adds keys to `extra`.
  static Options _authenticated() =>
      Options(extra: {AuthInterceptor.requiresAuth: true});

  Future<HealthResponseDto> getHealth() async {
    final response = await dio.get<Object?>(ApiEndpoints.health);
    return HealthResponseDto.fromJson(_jsonObject(response.data));
  }

  Future<AuthResponseDto> register(RegisterRequestDto request) async {
    final response = await dio.post<Object?>(
      ApiEndpoints.register,
      data: request.toJson(),
    );
    return AuthResponseDto.fromJson(_jsonObject(response.data));
  }

  Future<AuthResponseDto> login(LoginRequestDto request) async {
    final response = await dio.post<Object?>(
      ApiEndpoints.login,
      data: request.toJson(),
    );
    return AuthResponseDto.fromJson(_jsonObject(response.data));
  }

  /// Used by [AuthInterceptor] on its own Dio (without the interceptor).
  Future<AuthResponseDto> refresh(RefreshTokenRequestDto request) async {
    final response = await dio.post<Object?>(
      ApiEndpoints.refresh,
      data: request.toJson(),
    );
    return AuthResponseDto.fromJson(_jsonObject(response.data));
  }

  /// Needs no access token, so it works after the access token has expired.
  Future<void> logout(RefreshTokenRequestDto request) async {
    await dio.post<Object?>(ApiEndpoints.logout, data: request.toJson());
  }

  Future<UserDto> getMe() async {
    final response = await dio.get<Object?>(
      ApiEndpoints.me,
      options: _authenticated(),
    );
    return UserDto.fromJson(_jsonObject(response.data));
  }

  /// Not idempotent: never replayed into another session.
  Future<void> deleteMe(DeleteAccountRequestDto request) async {
    await dio.delete<Object?>(
      ApiEndpoints.me,
      data: request.toJson(),
      options: Options(
        extra: {
          AuthInterceptor.requiresAuth: true,
          AuthInterceptor.sameSessionReplayOnly: true,
        },
      ),
    );
  }

  /// Idempotent on the server (agreeing again keeps the first time).
  Future<UserDto> agreeToAi(int version) async {
    final response = await dio.post<Object?>(
      ApiEndpoints.aiConsent,
      data: {'version': version},
      options: _authenticated(),
    );
    return UserDto.fromJson(_jsonObject(response.data));
  }

  /// Returns `true` when the report was created (201), `false` when this user
  /// had reported the message before (200, the server keeps one report).
  Future<bool> reportMessage(String messageId, ReportRequestDto request) =>
      _report(ApiEndpoints.reportMessage(messageId), request);

  /// As [reportMessage], for a Gallery image.
  Future<bool> reportImage(String imageId, ReportRequestDto request) =>
      _report(ApiEndpoints.reportImage(imageId), request);

  Future<bool> _report(String path, ReportRequestDto request) async {
    final response = await dio.post<Object?>(
      path,
      data: request.toJson(),
      options: _authenticated(),
    );
    return response.statusCode == 201;
  }

  Future<UsageDto> getUsage() async {
    final response = await dio.get<Object?>(
      ApiEndpoints.usage,
      options: _authenticated(),
    );
    return UsageDto.fromJson(_jsonObject(response.data));
  }

  Future<ImagePageDto> getImages({String? before, required int size}) async {
    final response = await dio.get<Object?>(
      ApiEndpoints.images,
      queryParameters: {'size': size, 'before': ?before},
      options: _authenticated(),
    );
    return ImagePageDto.fromJson(_jsonObject(response.data));
  }

  Future<ConversationPageDto> getConversations({
    required int page,
    required int size,
  }) async {
    final response = await dio.get<Object?>(
      ApiEndpoints.conversations,
      queryParameters: {'page': page, 'size': size},
      options: _authenticated(),
    );
    return ConversationPageDto.fromJson(_jsonObject(response.data));
  }

  Future<ConversationDto> createConversation(
    CreateConversationRequestDto request,
  ) async {
    final response = await dio.post<Object?>(
      ApiEndpoints.conversations,
      data: request.toJson(),
      options: _authenticated(),
    );
    return ConversationDto.fromJson(_jsonObject(response.data));
  }

  Future<ConversationDto> renameConversation(
    String id,
    RenameConversationRequestDto request,
  ) async {
    final response = await dio.patch<Object?>(
      ApiEndpoints.conversation(id),
      data: request.toJson(),
      options: _authenticated(),
    );
    return ConversationDto.fromJson(_jsonObject(response.data));
  }

  Future<void> deleteConversation(String id) async {
    await dio.delete<Object?>(
      ApiEndpoints.conversation(id),
      options: _authenticated(),
    );
  }

  Future<MessagePageDto> getMessages(
    String conversationId, {
    String? before,
    required int size,
  }) async {
    final response = await dio.get<Object?>(
      ApiEndpoints.messages(conversationId),
      queryParameters: {'size': size, 'before': ?before},
      options: _authenticated(),
    );
    return MessagePageDto.fromJson(_jsonObject(response.data));
  }

  /// The server may take up to about 61 s (one AI retry), so this call waits
  /// longer than the default receive timeout.
  Future<ChatResponseDto> chat(
    String conversationId,
    ChatRequestDto request,
  ) async {
    final response = await dio.post<Object?>(
      ApiEndpoints.chat(conversationId),
      data: request.toJson(),
      // Not idempotent: never replayed into another session (AuthInterceptor).
      options: Options(
        extra: {
          AuthInterceptor.requiresAuth: true,
          AuthInterceptor.sameSessionReplayOnly: true,
        },
        receiveTimeout: chatReceiveTimeout,
      ),
    );
    return ChatResponseDto.fromJson(_jsonObject(response.data));
  }

  static const Duration chatReceiveTimeout = Duration(seconds: 70);

  /// Opens the reply stream; resolves once the response headers arrived (the
  /// backend checks ownership and capacity first, so errors come as normal
  /// JSON statuses). The body is read by the caller as Server-Sent Events.
  /// [cancelToken] aborts the request and, later, the open stream.
  Future<ResponseBody> chatStream(
    String conversationId,
    ChatRequestDto request, {
    CancelToken? cancelToken,
  }) => _stream(
    ApiEndpoints.chatStream(conversationId),
    request,
    cancelToken: cancelToken,
  );

  /// The Assistant's one send path (stage 7): like [chatStream], and with
  /// image generation on the reply may be an image (`pending`, then `done`).
  Future<ResponseBody> assistStream(
    String conversationId,
    ChatRequestDto request, {
    CancelToken? cancelToken,
  }) => _stream(
    ApiEndpoints.assistStream(conversationId),
    request,
    cancelToken: cancelToken,
  );

  Future<ResponseBody> _stream(
    String path,
    ChatRequestDto request, {
    CancelToken? cancelToken,
  }) async {
    final response = await dio.post<ResponseBody>(
      path,
      data: request.toJson(),
      cancelToken: cancelToken,
      options: Options(
        responseType: ResponseType.stream,
        headers: {Headers.acceptHeader: 'text/event-stream'},
        // Not idempotent: never replayed into another session. A replay only
        // ever happens on an error status, before any byte was streamed.
        extra: {
          AuthInterceptor.requiresAuth: true,
          AuthInterceptor.sameSessionReplayOnly: true,
        },
        // Until the headers arrive; the stream's own gaps are bounded by the
        // data source (the server sends a heartbeat every 15 s).
        receiveTimeout: streamOpenTimeout,
      ),
    );
    final body = response.data;
    if (body == null) throw const ServerException.invalidResponse();
    return body;
  }

  static const Duration streamOpenTimeout = Duration(seconds: 30);

  static Map<String, dynamic> _jsonObject(Object? data) {
    if (data is! Map<String, dynamic>) {
      throw const ServerException.invalidResponse();
    }
    return data;
  }
}

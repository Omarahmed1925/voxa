import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:dio/dio.dart';
import 'package:voxa/core/error/api_error_codes.dart';
import 'package:voxa/core/error/app_exception.dart';
import 'package:voxa/core/storage/token_storage.dart';
import 'package:voxa/data/data_sources/auth_remote_data_source.dart';
import 'package:voxa/data/data_sources/conversation_remote_data_source.dart';
import 'package:voxa/domain/models/auth_session.dart';
import 'package:voxa/domain/models/backend_health.dart';
import 'package:voxa/domain/models/conversation.dart';
import 'package:voxa/domain/models/conversation_page.dart';
import 'package:voxa/domain/models/login_request.dart';
import 'package:voxa/domain/models/register_request.dart';
import 'package:voxa/domain/models/user.dart';
import 'package:voxa/domain/repositories/health_repo.dart';

/// Test doubles shared by several test files. No network, no platform channels.

final User testUser = User(
  id: '0b6f7c3e-5d0a-4c1e-9a52-3f0f3b9e2a11',
  email: 'omar@example.com',
  displayName: 'Omar',
  createdAt: DateTime.utc(2026, 12, 6, 10),
  // An existing user who already agreed to the AI consent (spec 010); tests of
  // the consent flow use [testUserWithoutConsent].
  aiConsent: true,
);

/// A signed-in user who has not agreed to the AI consent yet.
final User testUserWithoutConsent = testUser.copyWith(aiConsent: false);

Map<String, dynamic> userJson() => {
  'id': testUser.id,
  'email': testUser.email,
  'displayName': testUser.displayName,
  'createdAt': '2026-12-06T10:00:00Z',
  'aiConsent': true,
};

Map<String, dynamic> authJson({
  required String accessToken,
  required String refreshToken,
}) => {
  'accessToken': accessToken,
  'refreshToken': refreshToken,
  'user': userJson(),
};

Map<String, dynamic> errorJson(String code, [String message = 'msg']) => {
  'code': code,
  'message': message,
  'timestamp': '2026-12-06T10:00:00Z',
};

class InMemoryTokenStorage implements TokenStorage {
  InMemoryTokenStorage({this.accessToken, this.refreshToken});

  String? accessToken;
  String? refreshToken;
  int clearCount = 0;

  @override
  Future<String?> readAccessToken() async => accessToken;

  @override
  Future<String?> readRefreshToken() async => refreshToken;

  @override
  Future<void> saveTokens({
    required String accessToken,
    required String refreshToken,
  }) async {
    this.accessToken = accessToken;
    this.refreshToken = refreshToken;
  }

  @override
  Future<void> clear() async {
    clearCount++;
    accessToken = null;
    refreshToken = null;
  }
}

/// Answers each request through [handler] instead of the network and records
/// every request it saw.
class StubAdapter implements HttpClientAdapter {
  StubAdapter(this.handler);

  final FutureOr<ResponseBody> Function(RequestOptions options) handler;
  final List<RequestOptions> requests = [];

  @override
  Future<ResponseBody> fetch(
    RequestOptions options,
    Stream<Uint8List>? requestStream,
    Future<void>? cancelFuture,
  ) async {
    requests.add(options);
    return handler(options);
  }

  @override
  void close({bool force = false}) {}
}

ResponseBody jsonResponse(int statusCode, Object body) =>
    ResponseBody.fromString(
      jsonEncode(body),
      statusCode,
      headers: {
        Headers.contentTypeHeader: [Headers.jsonContentType],
      },
    );

String? authorizationOf(RequestOptions options) =>
    options.headers['Authorization'] as String?;

class FakeHealthRepo implements HealthRepo {
  /// Each call returns a future the test completes, unless [autoHealthy].
  FakeHealthRepo({this.autoHealthy = false});

  final bool autoHealthy;
  final List<Completer<BackendHealth>> calls = [];

  static final BackendHealth healthy = BackendHealth(
    status: 'UP',
    version: '0.1.0',
    time: DateTime.utc(2026, 12, 6, 10),
  );

  @override
  Future<BackendHealth> checkHealth() {
    final call = Completer<BackendHealth>();
    calls.add(call);
    if (autoHealthy) call.complete(healthy);
    return call.future;
  }
}

/// Remote auth API double; plug behaviour in per test.
class FakeAuthRemoteDataSource implements AuthRemoteDataSource {
  Future<AuthSession> Function(LoginRequest request)? onLogin;
  Future<AuthSession> Function(RegisterRequest request)? onRegister;
  Future<User> Function()? onGetCurrentUser;
  Future<void> Function(String refreshToken)? onLogout;
  Future<void> Function(String password)? onDeleteAccount;
  final List<String> deleteAccountCalls = [];

  final List<LoginRequest> loginCalls = [];
  final List<RegisterRequest> registerCalls = [];
  final List<String> logoutCalls = [];
  int getCurrentUserCalls = 0;

  static AuthSession session({
    String accessToken = 'access-1',
    String refreshToken = 'refresh-1',
  }) => AuthSession(
    user: testUser,
    accessToken: accessToken,
    refreshToken: refreshToken,
  );

  @override
  Future<AuthSession> login(LoginRequest request) {
    loginCalls.add(request);
    return (onLogin ?? (_) async => session())(request);
  }

  @override
  Future<AuthSession> register(RegisterRequest request) {
    registerCalls.add(request);
    return (onRegister ?? (_) async => session())(request);
  }

  @override
  Future<User> getCurrentUser() {
    getCurrentUserCalls++;
    return (onGetCurrentUser ?? () async => testUser)();
  }

  @override
  Future<void> logout(String refreshToken) {
    logoutCalls.add(refreshToken);
    return (onLogout ?? (_) async {})(refreshToken);
  }

  @override
  Future<void> deleteAccount(String password) {
    deleteAccountCalls.add(password);
    return (onDeleteAccount ?? (_) async {})(password);
  }
}

// ---- conversations ----

/// The fixed "now" of Home tests: Sunday 2026-12-06, 15:00 local time.
final DateTime testNow = DateTime(2026, 12, 6, 15);

/// [count] conversations, newest first, one hour apart from [testNow] back.
List<Conversation> sampleConversations(int count, {String prefix = 'Chat'}) => [
  for (var i = 0; i < count; i++)
    Conversation(
      id: 'conv-$i',
      title: '$prefix $i',
      createdAt: testNow.subtract(Duration(hours: i + 1)),
      updatedAt: testNow.subtract(Duration(hours: i + 1)),
    ),
];

const ServerException conversationNotFound = ServerException(
  message: 'This conversation no longer exists.',
  statusCode: 404,
  code: ApiErrorCodes.conversationNotFound,
);

/// An in-memory `/conversations` backend with the server's paging and 404
/// rules. Each `on*` hook replaces one call; calls are recorded.
class FakeConversationRemoteDataSource implements ConversationRemoteDataSource {
  FakeConversationRemoteDataSource([List<Conversation>? items])
    : items = [...?items];

  /// Newest first, like the server's order.
  final List<Conversation> items;

  Future<ConversationPage> Function(int page, int size)? onList;
  Future<Conversation> Function()? onCreate;
  Future<Conversation> Function(String id, String title)? onRename;
  Future<void> Function(String id)? onDelete;

  final List<int> listCalls = [];
  int createCalls = 0;
  final List<(String, String)> renameCalls = [];
  final List<String> deleteCalls = [];
  int _created = 0;

  @override
  Future<ConversationPage> list({required int page, required int size}) {
    listCalls.add(page);
    final hook = onList;
    if (hook != null) return hook(page, size);
    return Future.value(pageOf(page, size));
  }

  ConversationPage pageOf(int page, int size) {
    final start = (page * size).clamp(0, items.length);
    final end = (start + size).clamp(0, items.length);
    return ConversationPage(
      items: items.sublist(start, end),
      page: page,
      size: size,
      hasNext: end < items.length,
    );
  }

  @override
  Future<Conversation> create({String? title}) async {
    createCalls++;
    final hook = onCreate;
    if (hook != null) return hook();
    final created = Conversation(
      id: 'new-${_created++}',
      title: title ?? 'New chat',
      createdAt: testNow,
      updatedAt: testNow,
    );
    items.insert(0, created);
    return created;
  }

  @override
  Future<Conversation> rename(String id, String title) async {
    renameCalls.add((id, title));
    final hook = onRename;
    if (hook != null) return hook(id, title);
    final index = items.indexWhere((c) => c.id == id);
    if (index < 0) throw conversationNotFound;
    final renamed = items
        .removeAt(index)
        .copyWith(title: title, updatedAt: testNow);
    items.insert(0, renamed);
    return renamed;
  }

  @override
  Future<void> delete(String id) async {
    deleteCalls.add(id);
    final hook = onDelete;
    if (hook != null) return hook(id);
    final index = items.indexWhere((c) => c.id == id);
    if (index < 0) throw conversationNotFound;
    items.removeAt(index);
  }
}

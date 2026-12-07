/// Backend endpoint paths, relative to [AppConfig.apiBaseUrl].
class ApiEndpoints {
  const ApiEndpoints._();

  static const String health = '/api/v1/health';

  /// Every path under this prefix is public and never triggers a token refresh.
  static const String authPrefix = '/api/v1/auth/';
  static const String register = '${authPrefix}register';
  static const String login = '${authPrefix}login';
  static const String refresh = '${authPrefix}refresh';
  static const String logout = '${authPrefix}logout';

  static const String me = '/api/v1/me';

  static const String conversations = '/api/v1/conversations';

  /// One conversation. [id] is a server-issued UUID; it is still encoded.
  static String conversation(String id) =>
      '$conversations/${Uri.encodeComponent(id)}';

  /// Messages of one conversation (keyset paged with `before`).
  static String messages(String id) => '${conversation(id)}/messages';

  /// Send a message and get the assistant's reply (not streamed).
  static String chat(String id) => '${conversation(id)}/chat';

  /// Send a message and stream the reply as Server-Sent Events.
  static String chatStream(String id) => '${conversation(id)}/chat/stream';
}

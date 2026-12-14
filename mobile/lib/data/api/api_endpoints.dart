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

  /// The first-use AI consent (spec 010).
  static const String aiConsent = '/api/v1/me/ai-consent';

  /// Report an assistant message (text or image).
  static String reportMessage(String messageId) =>
      '/api/v1/messages/${Uri.encodeComponent(messageId)}/report';

  /// Report a Gallery image.
  static String reportImage(String imageId) =>
      '$images/${Uri.encodeComponent(imageId)}/report';

  /// Feature flags now; usage counts and limits from stage 8.
  static const String usage = '/api/v1/me/usage';

  /// The Gallery list (keyset paged with `before`).
  static const String images = '/api/v1/images';

  static final RegExp _imagePath = RegExp(r'^/api/v1/images/[0-9a-fA-F-]{36}$');

  /// Whether [path] is an image of this API. The app sends its access token
  /// only to these paths, never to a URL from elsewhere.
  static bool isImagePath(String? path) =>
      path != null && _imagePath.hasMatch(path);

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

  /// Send a message; the reply is text or, with image generation on, an
  /// image. Streamed as Server-Sent Events like [chatStream].
  static String assistStream(String id) => '${conversation(id)}/assist/stream';
}

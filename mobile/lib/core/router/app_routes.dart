/// Route paths. Route strings appear only here.
class AppRoutes {
  const AppRoutes._();

  static const String splash = '/';
  static const String login = '/login';
  static const String register = '/register';
  static const String home = '/home';

  /// Account, today's usage, Log out and Delete account (stage 8).
  static const String profile = '/profile';

  /// The user's generated images (stage 7).
  static const String gallery = '/gallery';

  /// One conversation (the Assistant). Pattern for go_router; build paths
  /// with [chatPath].
  static const String chat = '/chat/:id';

  static String chatPath(String conversationId) =>
      '/chat/${Uri.encodeComponent(conversationId)}';
}

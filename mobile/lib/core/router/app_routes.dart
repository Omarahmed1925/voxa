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

  /// Talk mode (spec 011): the full-screen voice loop over a chat, a child
  /// route of [chat], so the consent and sign-in guards of the chat apply.
  static const String talk = 'talk';

  static String talkPath(String conversationId) =>
      '${chatPath(conversationId)}/$talk';

  /// The first-use AI consent (spec 010), shown instead of a chat until the
  /// user agrees. `next` is the chat to open after "Agree".
  static const String aiConsent = '/ai-consent';

  static String aiConsentPath({String? next}) => next == null
      ? aiConsent
      : '$aiConsent?next=${Uri.encodeQueryComponent(next)}';
}

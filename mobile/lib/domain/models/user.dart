/// The signed-in Voxa user.
class User {
  final String id;
  final String email;
  final String displayName;
  final DateTime createdAt;

  /// The user agreed (to the server's current consent version) that their
  /// messages and image prompts go to Google Gemini. Until then the chat is
  /// behind the consent screen and the server refuses every AI request.
  final bool aiConsent;

  const User({
    required this.id,
    required this.email,
    required this.displayName,
    required this.createdAt,
    this.aiConsent = false,
  });

  User copyWith({bool? aiConsent}) => User(
    id: id,
    email: email,
    displayName: displayName,
    createdAt: createdAt,
    aiConsent: aiConsent ?? this.aiConsent,
  );
}

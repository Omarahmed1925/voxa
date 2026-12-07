/// Title rules. Mirror of the backend's `ConversationRules.java` and the
/// request DTOs: trimmed, 1..100 Unicode code points (Postgres `char_length`),
/// no control characters. Change both sides together.
class ConversationRules {
  const ConversationRules._();

  static const int titleMaxCodePoints = 100;
  static const int pageSize = 20;

  static final RegExp _controlCharacter = RegExp(r'\p{Cc}', unicode: true);

  static const String emptyTitle = "Title can't be empty";
  static const String tooLong = 'Up to 100 characters';
  static const String controlCharacters =
      "Title can't contain line breaks or tabs";

  /// The error to show under the field, or `null` when [raw] is valid.
  static String? validateTitle(String raw) {
    final title = raw.trim();
    if (title.isEmpty) return emptyTitle;
    if (title.runes.length > titleMaxCodePoints) return tooLong;
    if (_controlCharacter.hasMatch(title)) return controlCharacters;
    return null;
  }
}

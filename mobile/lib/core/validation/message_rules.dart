/// Chat input rules, mirroring the backend (`MessageRules`).
class MessageRules {
  const MessageRules._();

  /// Code points (runes), like the backend.
  static const int maxLength = 4000;

  /// The counter appears only from here on.
  static const int counterThreshold = 3600;

  static const int pageSize = 30;

  /// True when [text] can be sent: not blank, within [maxLength].
  static bool canSend(String text) {
    final trimmed = text.trim();
    return trimmed.isNotEmpty && trimmed.runes.length <= maxLength;
  }
}

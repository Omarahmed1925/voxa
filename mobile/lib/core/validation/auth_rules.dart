/// Input rules for registration and login. Mirror of the backend's
/// `AuthRules.java`; change both together.
class AuthRules {
  const AuthRules._();

  /// Checked on the trimmed email. Deliberately simple; identical on both sides.
  static final RegExp emailPattern = RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$');
  static const int emailMaxLength = 254;

  /// Counted in Unicode code points (`runes`), so "pässwörd1" is 9.
  static const int passwordMinCodePoints = 8;

  /// BCrypt only reads 72 bytes; the backend rejects longer new passwords.
  static const int passwordMaxUtf8Bytes = 72;
  static final RegExp letter = RegExp(r'\p{L}', unicode: true);
  static final RegExp asciiDigit = RegExp(r'[0-9]');

  /// Code points after trimming (Postgres `char_length`).
  static const int displayNameMinCodePoints = 2;
  static const int displayNameMaxCodePoints = 50;
}

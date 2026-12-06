import 'dart:convert';

import 'package:voxa/core/validation/auth_rules.dart';

/// Form validators mirroring the backend rules. Each returns `null` when valid,
/// otherwise the message to show under the field. Messages never echo input.
class AuthValidators {
  const AuthValidators._();

  static const String emailRequired = 'Enter your email';
  static const String emailInvalid = 'Enter a valid email address';
  static const String emailTooLong = 'Email is too long';
  static const String passwordRequired = 'Enter your password';
  static const String passwordTooShort = 'Use at least 8 characters';
  static const String passwordTooLong =
      'Use at most 72 bytes - try a shorter password';
  static const String passwordNoLetter = 'Include at least one letter';
  static const String passwordNoDigit = 'Include at least one number';

  /// Shown under the Register password field before the user types, so the
  /// rules are known up front (8+ characters, a letter, a digit).
  static const String newPasswordHint =
      'At least 8 characters, with a letter and a number';
  static const String nameRequired = 'Enter your name';
  static const String nameLength = 'Name must be 2-50 characters';

  static String? email(String? value) {
    final email = (value ?? '').trim();
    if (email.isEmpty) return emailRequired;
    if (email.length > AuthRules.emailMaxLength) return emailTooLong;
    if (!AuthRules.emailPattern.hasMatch(email)) return emailInvalid;
    return null;
  }

  /// Registration: the full password policy. The password is never trimmed.
  static String? newPassword(String? value) {
    final password = value ?? '';
    if (password.isEmpty) return passwordRequired;
    if (password.runes.length < AuthRules.passwordMinCodePoints) {
      return passwordTooShort;
    }
    if (utf8.encode(password).length > AuthRules.passwordMaxUtf8Bytes) {
      return passwordTooLong;
    }
    if (!AuthRules.letter.hasMatch(password)) return passwordNoLetter;
    if (!AuthRules.asciiDigit.hasMatch(password)) return passwordNoDigit;
    return null;
  }

  /// Login: required only, so an old password that predates a rule still works.
  static String? loginPassword(String? value) =>
      (value ?? '').isEmpty ? passwordRequired : null;

  static String? displayName(String? value) {
    final name = (value ?? '').trim();
    if (name.isEmpty) return nameRequired;
    final length = name.runes.length;
    if (length < AuthRules.displayNameMinCodePoints ||
        length > AuthRules.displayNameMaxCodePoints) {
      return nameLength;
    }
    return null;
  }
}

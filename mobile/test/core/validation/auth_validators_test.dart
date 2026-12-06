import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:voxa/core/validation/auth_validators.dart';

/// The shared mirror table (spec §3.4). The backend's AuthValidationTest
/// asserts the same cases.
void main() {
  final email255 = '${'a' * 243}@example.com';
  final tooManyBytes = 'a1${'é' * 36}';

  test('mirror inputs have the expected sizes', () {
    expect(email255.length, 255);
    expect(utf8.encode(tooManyBytes).length, 74);
    expect('😀😀'.runes.length, 2);
  });

  group('email', () {
    test(
      'valid',
      () => expect(AuthValidators.email('omar@example.com'), isNull),
    );
    test('trimmed before checking', () {
      expect(AuthValidators.email('  omar@example.com '), isNull);
    });
    for (final (input, message) in [
      ('omar@example', AuthValidators.emailInvalid),
      ('omar example.com', AuthValidators.emailInvalid),
      ('', AuthValidators.emailRequired),
      (null, AuthValidators.emailRequired),
    ]) {
      test('invalid: "$input"', () {
        expect(AuthValidators.email(input), message);
      });
    }
    test('invalid: 255 characters', () {
      expect(AuthValidators.email(email255), AuthValidators.emailTooLong);
    });
  });

  group('new password', () {
    for (final valid in ['abcdefg1', 'pässwörd1']) {
      test(
        'valid: $valid',
        () => expect(AuthValidators.newPassword(valid), isNull),
      );
    }
    for (final (input, message) in [
      ('', AuthValidators.passwordRequired),
      ('abcdef1', AuthValidators.passwordTooShort),
      ('abcdefgh', AuthValidators.passwordNoDigit),
      ('12345678', AuthValidators.passwordNoLetter),
    ]) {
      test('invalid: "$input"', () {
        expect(AuthValidators.newPassword(input), message);
      });
    }
    test('invalid: 74 UTF-8 bytes', () {
      expect(
        AuthValidators.newPassword(tooManyBytes),
        AuthValidators.passwordTooLong,
      );
    });
    test('never trimmed: spaces count as characters', () {
      expect(AuthValidators.newPassword('   abc1   '), isNull);
    });
  });

  group('login password', () {
    test('required only', () {
      expect(AuthValidators.loginPassword(''), AuthValidators.passwordRequired);
      expect(AuthValidators.loginPassword('x'), isNull);
    });
  });

  group('display name', () {
    for (final valid in ['Al', 'n' * 50, '😀😀', '  Al  ']) {
      test('valid: "$valid"', () {
        expect(AuthValidators.displayName(valid), isNull);
      });
    }
    for (final (input, message) in [
      ('A', AuthValidators.nameLength),
      ('  A  ', AuthValidators.nameLength),
      ('n' * 51, AuthValidators.nameLength),
      ('😀', AuthValidators.nameLength),
      ('', AuthValidators.nameRequired),
      ('   ', AuthValidators.nameRequired),
    ]) {
      test('invalid: "$input"', () {
        expect(AuthValidators.displayName(input), message);
      });
    }
  });
}

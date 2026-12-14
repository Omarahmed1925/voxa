import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Spec 007 AC29 (and 004's rule): the app never talks to the AI provider.
/// No Gemini key, host, model or SDK anywhere in the app's code, config or
/// native projects; only the backend holds them. Spec 010: the product name
/// itself ("Google Gemini" on the AI consent screen) is user-facing text and
/// allowed; model ids (`gemini-…`) and key or config names (`GEMINI_…`,
/// `gemini_…`) are not.
final RegExp _provider = RegExp(
  r'generativelanguage|googleapis\.com/v1|gemini[-_]|AIza[0-9A-Za-z_\-]{10,}|'
  r'google_generative_ai|firebase_vertexai|firebase_ai',
  caseSensitive: false,
);

bool mentionsProvider(String source) => _provider.hasMatch(source);

Iterable<File> _sources() sync* {
  for (final root in ['lib', 'android', 'ios', 'web']) {
    final dir = Directory(root);
    if (!dir.existsSync()) continue;
    for (final entity in dir.listSync(recursive: true)) {
      if (entity is! File) continue;
      final path = entity.path.replaceAll(r'\', '/');
      if (path.contains('/build/') || path.contains('/.gradle/')) continue;
      if (!RegExp(
        r'\.(dart|kt|kts|java|xml|gradle|properties|plist|swift|'
        r'json|yaml|html|js)$',
      ).hasMatch(path)) {
        continue;
      }
      yield entity;
    }
  }
  yield File('pubspec.yaml');
  yield File('pubspec.lock');
}

void main() {
  test('no Gemini key, host or SDK in the app', () {
    final offenders = [
      for (final file in _sources())
        if (mentionsProvider(file.readAsStringSync())) file.path,
    ];
    expect(offenders, isEmpty);
  });

  test('the check catches a key, a host and an SDK (negative control)', () {
    expect(mentionsProvider('AIzaSyD-abcdefghijklmnopqrstuvwx'), isTrue);
    expect(
      mentionsProvider('https://generativelanguage.googleapis.com/v1beta'),
      isTrue,
    );
    expect(mentionsProvider('gemini-3.1-flash-lite-image'), isTrue);
    expect(mentionsProvider('google_generative_ai: ^0.4.0'), isTrue);
    expect(
      mentionsProvider("String.fromEnvironment('GEMINI_API_KEY')"),
      isTrue,
    );
    expect(mentionsProvider('gemini_model: flash'), isTrue);
    // The consent screen names the provider to the user (Apple 5.1.2(i)).
    expect(
      mentionsProvider('made by Gemini, an AI service from Google'),
      isFalse,
    );
    expect(
      mentionsProvider("static const images = '/api/v1/images';"),
      isFalse,
    );
  });
}

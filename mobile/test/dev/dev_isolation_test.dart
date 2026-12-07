import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// The design specimen must never ship: nothing outside `lib/dev/` may
/// import it, so a release build of `lib/main.dart` cannot reach it.
void main() {
  test('no file outside lib/dev imports lib/dev', () {
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.uri.pathSegments.contains('dev') &&
            file.readAsStringSync().contains('package:voxa/dev/'))
          file.path,
    ];
    expect(offenders, isEmpty);
  });
}

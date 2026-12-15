import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Matches an import or export of lib/dev, by package URI
/// (`package:voxa/dev/...`) or by relative path (`'dev/...'`,
/// `'../dev/...'`, `'../../dev/...'`).
final RegExp _devImport = RegExp(
  r'''^\s*(import|export)\s+['"](package:voxa/dev/|(\.\./)*dev/|\./dev/)''',
  multiLine: true,
);

bool importsDev(String source) => _devImport.hasMatch(source);

/// The design specimen must never ship: nothing outside `lib/dev/` may
/// import it, so a release build of `lib/main.dart` cannot reach it.
void main() {
  test('no file outside lib/dev imports lib/dev', () {
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.uri.pathSegments.contains('dev') &&
            importsDev(file.readAsStringSync()))
          file.path,
    ];
    expect(offenders, isEmpty);
  });

  test('the check catches package and relative imports (negative control)', () {
    expect(importsDev("import 'package:voxa/dev/main_specimen.dart';"), isTrue);
    expect(importsDev("import '../dev/design_specimen_screen.dart';"), isTrue);
    expect(importsDev("import '../../dev/x.dart';"), isTrue);
    expect(importsDev("import 'dev/x.dart';"), isTrue);
    expect(importsDev('export "./dev/x.dart";'), isTrue);
    expect(
      importsDev("import 'package:voxa/widgets/dev_tools.dart';"),
      isFalse,
    );
    expect(importsDev("import '../device/x.dart';"), isFalse);
    expect(importsDev('// see lib/dev/ for the specimen'), isFalse);
  });

  test('spec 012 AC30: no splash demo hook outside lib/dev', () {
    final hook = RegExp(
      r'SPLASH_(T|STEP|SCALE|THEME|DEMO|ERROR|FAIL_MS)\b|timeDilation|'
      r'main_splash_demo',
    );
    final offenders = [
      for (final file in Directory('lib').listSync(recursive: true))
        if (file is File &&
            file.path.endsWith('.dart') &&
            !file.uri.pathSegments.contains('dev') &&
            hook.hasMatch(file.readAsStringSync()))
          file.path,
    ];
    expect(offenders, isEmpty);
    final main = File('lib/main.dart').readAsStringSync();
    expect(importsDev(main), isFalse);
    expect(hook.hasMatch(main), isFalse);
    // Negative control: the demo itself does match.
    expect(
      hook.hasMatch(File('lib/dev/main_splash_demo.dart').readAsStringSync()),
      isTrue,
    );
  });
}

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

/// Spec 009 AC19: the safe release-prep config stays in place (the release
/// job audits the content on a Mac and in the merged release manifest).
void main() {
  String read(String path) => File(path).readAsStringSync();

  test('Android: Auto Backup off, secure-storage prefs excluded from backup '
      'and device transfer', () {
    final manifest = read('android/app/src/main/AndroidManifest.xml');
    expect(manifest, contains('android:allowBackup="false"'));
    expect(manifest, contains('android:fullBackupContent="@xml/backup_rules"'));
    expect(
      manifest,
      contains('android:dataExtractionRules="@xml/data_extraction_rules"'),
    );
    for (final rules in [
      read('android/app/src/main/res/xml/backup_rules.xml'),
      read('android/app/src/main/res/xml/data_extraction_rules.xml'),
    ]) {
      expect(rules, contains('path="FlutterSecureStorage.xml"'));
      expect(rules, contains('path="FlutterSecureKeyStorage.xml"'));
    }
  });

  test('iOS: deployment target 15.0 everywhere, Podfile platform and '
      'framework MinimumOSVersion 15.0', () {
    final project = read('ios/Runner.xcodeproj/project.pbxproj');
    final targets = RegExp(r'IPHONEOS_DEPLOYMENT_TARGET = ([0-9.]+);')
        .allMatches(project)
        .map((m) => m[1])
        .toList();
    expect(targets, hasLength(3));
    expect(targets.toSet(), {'15.0'});
    expect(read('ios/Podfile'), contains("platform :ios, '15.0'"));
    // The embedded Flutter framework's own minimum (store-compliance round 1).
    final frameworkInfo = read('ios/Flutter/AppFrameworkInfo.plist');
    expect(
      RegExp(r'<key>MinimumOSVersion</key>\s*<string>([0-9.]+)</string>')
          .firstMatch(frameworkInfo)?[1],
      '15.0',
    );
  });

  test('iOS privacy manifest: well-formed skeleton, no tracking, in the app '
      'resources', () {
    final plist = read('ios/Runner/PrivacyInfo.xcprivacy');
    expect(plist, startsWith('<?xml version="1.0" encoding="UTF-8"?>'));
    // Well-formed enough for a plist: every opened element is closed.
    for (final tag in ['plist', 'dict', 'array']) {
      expect(
        '<$tag>'.allMatches(plist).length + '<$tag '.allMatches(plist).length,
        '</$tag>'.allMatches(plist).length,
        reason: tag,
      );
    }
    expect(
      RegExp(r'<key>NSPrivacyTracking</key>\s*<false/>').hasMatch(plist),
      isTrue,
    );
    expect(
      RegExp(r'<key>NSPrivacyTrackingDomains</key>\s*<array/>').hasMatch(plist),
      isTrue,
    );
    for (final type in [
      'EmailAddress',
      'Name',
      'OtherUserContent',
      'AudioData',
    ]) {
      expect(plist, contains('NSPrivacyCollectedDataType$type'));
    }
    final project = read('ios/Runner.xcodeproj/project.pbxproj');
    expect(project, contains('PrivacyInfo.xcprivacy in Resources */,'));
  });
}

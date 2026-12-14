import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_manifest.dart';

/// Spec 010 AC14: tool/check_manifest.dart, with negative controls (each
/// unsafe change to a good manifest is caught).
void main() {
  final allowed = parseAllowlist(
    File('tool/manifest_allowlist.txt').readAsStringSync(),
  );

  const good = '''
<manifest xmlns:android="http://schemas.android.com/apk/res/android" package="com.omar.voxa">
    <uses-permission android:name="android.permission.INTERNET" />
    <uses-permission android:name="android.permission.RECORD_AUDIO" />
    <permission android:name="com.omar.voxa.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION" android:protectionLevel="signature" />
    <uses-permission android:name="com.omar.voxa.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION" />
    <queries>
        <intent>
            <action android:name="android.speech.RecognitionService" />
        </intent>
    </queries>
    <application
        android:name="android.app.Application"
        android:allowBackup="false"
        android:usesCleartextTraffic="false"
        android:label="Voxa">
    </application>
</manifest>
''';

  test('the allowlist holds exactly the declared permissions', () {
    expect(allowed, {
      'android.permission.INTERNET',
      'android.permission.RECORD_AUDIO',
      'com.omar.voxa.DYNAMIC_RECEIVER_NOT_EXPORTED_PERMISSION',
    });
  });

  test('a safe release manifest passes', () {
    expect(checkManifest(good, allowed), isEmpty);
  });

  final unsafe = <String, String>{
    'an extra permission': good.replaceFirst(
      '<queries>',
      '<uses-permission android:name="android.permission.BLUETOOTH_CONNECT" />\n<queries>',
    ),
    'cleartext allowed': good.replaceFirst(
      'usesCleartextTraffic="false"',
      'usesCleartextTraffic="true"',
    ),
    'cleartext not stated': good.replaceFirst(
      'android:usesCleartextTraffic="false"',
      '',
    ),
    'a network security config': good.replaceFirst(
      'android:label',
      'android:networkSecurityConfig="@xml/network_security_config" android:label',
    ),
    'debuggable': good.replaceFirst(
      'android:label',
      'android:debuggable="true" android:label',
    ),
    'backup on': good.replaceFirst('allowBackup="false"', 'allowBackup="true"'),
    'no RecognitionService query': good.replaceFirst(
      'android.speech.RecognitionService',
      'android.intent.action.PROCESS_TEXT',
    ),
  };
  for (final MapEntry(key: name, value: manifest) in unsafe.entries) {
    test('negative control: $name fails', () {
      expect(checkManifest(manifest, allowed), hasLength(1));
    });
  }

  group('iOS Info.plist usage keys', () {
    final info = File('ios/Runner/Info.plist').readAsStringSync();

    test('the app\'s Info.plist passes', () {
      expect(checkInfoPlist(info), isEmpty);
    });

    test('negative control: a camera prompt fails', () {
      final withCamera = info.replaceFirst(
        '<key>LSRequiresIPhoneOS</key>',
        '<key>NSCameraUsageDescription</key>\n\t<string>x</string>\n'
            '\t<key>LSRequiresIPhoneOS</key>',
      );
      expect(checkInfoPlist(withCamera), [
        'iOS usage key not allowed: NSCameraUsageDescription',
      ]);
    });

    test('negative control: an empty microphone string fails', () {
      final empty = info.replaceFirst(
        RegExp(r'(<key>NSMicrophoneUsageDescription</key>\s*<string>)[^<]*'),
        r'<key>NSMicrophoneUsageDescription</key><string>',
      );
      expect(checkInfoPlist(empty), hasLength(1));
    });
  });

  group('release URLs (round 2)', () {
    test('https URLs pass; no flags means no URL check', () {
      expect(
        checkReleaseUrls(
          flags([
            '--api-base-url=https://api.voxa.example',
            '--privacy-policy-url=https://api.voxa.example/privacy',
          ]),
        ),
        isEmpty,
      );
      expect(checkReleaseUrls(flags(['x.xml'])), isEmpty);
    });

    test('negative controls: the emulator default, a missing or a non-https '
        'privacy URL fail', () {
      for (final args in [
        ['--api-base-url=http://10.0.2.2:8080'],
        [
          '--api-base-url=http://10.0.2.2:8080',
          '--privacy-policy-url=http://10.0.2.2:8080/privacy',
        ],
        [
          '--api-base-url=https://api.voxa.example',
          '--privacy-policy-url=http://api.voxa.example/privacy',
        ],
        ['--api-base-url=https://', '--privacy-policy-url=https://x.example'],
      ]) {
        expect(checkReleaseUrls(flags(args)), hasLength(1), reason: '$args');
      }
    });
  });
}

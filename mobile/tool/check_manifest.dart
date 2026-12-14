// Spec 010 AC14: checks the merged release AndroidManifest.xml that Gradle writes (not the source
// manifests, which miss the plugins' additions).
//
//   flutter build apk --release
//   dart run tool/check_manifest.dart [merged-manifest] [allowlist] [Info.plist]
//       [--api-base-url=https://<host> --privacy-policy-url=https://<host>/privacy]
//
// With the two URL flags (the values a store build passes as --dart-define) it also fails unless both
// are https:// (the same rule main.dart enforces at startup in release mode, lib/core/config/release_config.dart).
//
// Fails (exit 1) when the release manifest
//  - declares a permission that is not in tool/manifest_allowlist.txt,
//  - allows cleartext HTTP (usesCleartextTraffic not "false", or any networkSecurityConfig),
//  - is debuggable or allows backup,
//  - lacks the package-visibility query for the speech RecognitionService (Android 11+);
// or when the iOS Info.plist asks for any usage description other than microphone and speech
// recognition, or leaves one of them empty.
// Exit 2: the files are missing (run the release build first).
import 'dart:io';

import 'package:voxa/core/config/release_config.dart';

const defaultManifest =
    'build/app/intermediates/merged_manifest/release/processReleaseMainManifest/AndroidManifest.xml';
const defaultAllowlist = 'tool/manifest_allowlist.txt';
const defaultInfoPlist = 'ios/Runner/Info.plist';

/// The only iOS permission prompts Voxa may show (voice input).
const allowedUsageKeys = {
  'NSMicrophoneUsageDescription',
  'NSSpeechRecognitionUsageDescription',
};

/// The problems found in the iOS [infoPlist]; empty when it passes.
List<String> checkInfoPlist(String infoPlist) {
  final problems = <String>[];
  final usage = {
    for (final m in RegExp(
      r'<key>(NS\w+UsageDescription)</key>\s*<string>([^<]*)</string>',
    ).allMatches(infoPlist))
      m[1]!: m[2]!.trim(),
  };
  final declared = RegExp(r'<key>(NS\w+UsageDescription)</key>')
      .allMatches(infoPlist)
      .map((m) => m[1]!)
      .toSet();
  for (final key in declared.difference(allowedUsageKeys).toList()..sort()) {
    problems.add('iOS usage key not allowed: $key');
  }
  for (final key in allowedUsageKeys) {
    if ((usage[key] ?? '').isEmpty) {
      problems.add('iOS usage key missing or empty: $key');
    }
  }
  return problems;
}

/// The problems found in [manifest] (merged XML) against [allowed]
/// permissions; empty when it passes.
List<String> checkManifest(String manifest, Set<String> allowed) {
  final problems = <String>[];
  final permissions = RegExp(
    r'<uses-permission(?:-sdk-23)?\b[^>]*?android:name="([^"]+)"',
  ).allMatches(manifest).map((m) => m[1]!).toSet();
  for (final permission in permissions.difference(allowed).toList()..sort()) {
    problems.add('permission not in the allowlist: $permission');
  }
  final application = RegExp(r'<application\b[^>]*>').firstMatch(manifest)?[0];
  if (application == null) {
    return [...problems, 'no <application> element'];
  }
  String? attribute(String name) =>
      RegExp('android:$name="([^"]*)"').firstMatch(application)?[1];
  if (attribute('usesCleartextTraffic') != 'false') {
    problems.add(
      'usesCleartextTraffic is not "false" (release must be HTTPS only)',
    );
  }
  if (attribute('networkSecurityConfig') != null) {
    problems.add(
      'networkSecurityConfig is set (it belongs to the debug build only)',
    );
  }
  if (attribute('debuggable') == 'true') {
    problems.add('the release manifest is debuggable');
  }
  if (attribute('allowBackup') != 'false') {
    problems.add('allowBackup is not "false"');
  }
  if (!RegExp(r'<action\s+android:name="android\.speech\.RecognitionService"')
      .hasMatch(manifest)) {
    problems.add('<queries> lacks android.speech.RecognitionService');
  }
  return problems;
}

/// The allowlist file: one permission per line; `#` comments and blank lines
/// are ignored.
Set<String> parseAllowlist(String text) => text
    .split('\n')
    .map((line) => line.trim())
    .where((line) => line.isNotEmpty && !line.startsWith('#'))
    .toSet();

/// The `--name=value` flags of [args].
Map<String, String> flags(List<String> args) => {
  for (final arg in args.where((a) => a.startsWith('--')))
    arg.substring(2).split('=').first: arg.contains('=')
        ? arg.substring(arg.indexOf('=') + 1)
        : '',
};

/// The release URL problems for the given flags; empty when not asked for.
List<String> checkReleaseUrls(Map<String, String> flags) {
  final api = flags['api-base-url'];
  final privacy = flags['privacy-policy-url'];
  if (api == null && privacy == null) return const [];
  final problem = releaseUrlProblem(
    apiBaseUrl: api ?? '',
    privacyPolicyUrl: privacy ?? '',
  );
  return [?problem];
}

void main(List<String> allArgs) {
  final args = allArgs.where((a) => !a.startsWith('--')).toList();
  final manifestFile = File(args.isNotEmpty ? args[0] : defaultManifest);
  final allowlistFile = File(args.length > 1 ? args[1] : defaultAllowlist);
  final infoPlistFile = File(args.length > 2 ? args[2] : defaultInfoPlist);
  for (final file in [manifestFile, allowlistFile, infoPlistFile]) {
    if (!file.existsSync()) {
      stderr.writeln(
        'Missing ${file.path}. Run `flutter build apk --release` in mobile/ first.',
      );
      exit(2);
    }
  }
  final problems = [
    ...checkManifest(
      manifestFile.readAsStringSync(),
      parseAllowlist(allowlistFile.readAsStringSync()),
    ),
    ...checkInfoPlist(infoPlistFile.readAsStringSync()),
    ...checkReleaseUrls(flags(allArgs)),
  ];
  if (problems.isEmpty) {
    stdout.writeln(
      'OK: release manifest (${manifestFile.path}) and ${infoPlistFile.path}',
    );
    return;
  }
  for (final problem in problems) {
    stderr.writeln('ERROR: $problem');
  }
  exit(1);
}

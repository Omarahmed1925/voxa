/// Spec 010 round 2 (store and security review): a release build must talk to
/// the hosted backend over HTTPS. A build without `--dart-define=API_BASE_URL`
/// would ship the emulator URL (`http://10.0.2.2:8080`), which release builds
/// cannot reach (cleartext is off) and which breaks the privacy link too.
///
/// Returns what is wrong, or `null` when both URLs are `https://` with a host.
/// Pure Dart: `main.dart` checks it at startup in release mode, and
/// `tool/check_manifest.dart --api-base-url=… --privacy-policy-url=…` checks
/// the values before a store build.
String? releaseUrlProblem({
  required String apiBaseUrl,
  required String privacyPolicyUrl,
}) {
  final problems = <String>[
    if (!_isHttps(apiBaseUrl)) 'API_BASE_URL must be an https:// URL',
    if (!_isHttps(privacyPolicyUrl))
      'PRIVACY_POLICY_URL must be an https:// URL',
  ];
  if (problems.isEmpty) return null;
  return '${problems.join('; ')}. Build with '
      '--dart-define=API_BASE_URL=https://<host> '
      '--dart-define=PRIVACY_POLICY_URL=https://<host>/privacy '
      '(docs/release.md).';
}

bool _isHttps(String value) {
  final uri = Uri.tryParse(value.trim());
  return uri != null && uri.scheme == 'https' && uri.host.isNotEmpty;
}

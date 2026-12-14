/// Build-time configuration passed with `--dart-define`.
class AppConfig {
  const AppConfig._();

  /// Product name shown in the UI (app title, Login, Splash). One place to change it.
  static const String appName = 'Voxa';

  /// Backend base URL. The default reaches the host machine's localhost from the
  /// Android emulator. Override for other targets, for example:
  /// `flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8080`.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080',
  );

  /// The public privacy policy, opened from the AI consent screen. Defaults to
  /// the page the backend serves (`GET /privacy`); a release build passes the
  /// hosted HTTPS address: `--dart-define=PRIVACY_POLICY_URL=https://…`.
  static const String privacyPolicyUrl = String.fromEnvironment(
    'PRIVACY_POLICY_URL',
    defaultValue: '$apiBaseUrl/privacy',
  );
}

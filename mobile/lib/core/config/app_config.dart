/// Build-time configuration passed with `--dart-define`.
class AppConfig {
  const AppConfig._();

  /// Backend base URL. The default reaches the host machine's localhost from the
  /// Android emulator. Override for other targets, for example:
  /// `flutter run --dart-define=API_BASE_URL=http://192.168.1.20:8080`.
  static const String apiBaseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://10.0.2.2:8080',
  );
}

/// Opens this app's page in the system Settings (to change a permission
/// the OS no longer prompts for).
abstract interface class AppSettingsOpener {
  /// `false` when the settings page could not be opened.
  Future<bool> open();
}

import 'package:permission_handler/permission_handler.dart';
import 'package:voxa/domain/voice/app_settings_opener.dart';

/// Opens the app's system Settings page (permission_handler).
class PermissionHandlerSettingsOpener implements AppSettingsOpener {
  const PermissionHandlerSettingsOpener();

  @override
  Future<bool> open() async {
    try {
      return await openAppSettings();
    } on Exception {
      return false;
    }
  }
}

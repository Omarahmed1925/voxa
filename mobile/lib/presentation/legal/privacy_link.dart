import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:url_launcher/url_launcher.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/widgets/app_toast.dart';

/// Opens [url] outside the app; `false` when nothing could open it. Tests
/// replace it.
typedef UrlOpener = Future<bool> Function(Uri url);

final urlOpenerProvider = Provider<UrlOpener>(
  (ref) =>
      (url) => launchUrl(url, mode: LaunchMode.externalApplication),
);

/// The in-app ways to the privacy policy (spec 010; Play User Data "within the
/// app", Apple 5.1.1(i) "easily accessible"): the AI consent screen, Profile
/// and Create account all open the same page and say so when they cannot.
abstract final class PrivacyLink {
  static const String label = 'Privacy policy';
  static const String failed = 'Couldn’t open the privacy policy.';

  static Future<void> open(BuildContext context, WidgetRef ref) async {
    final opened = await ref.read(urlOpenerProvider)(
      Uri.parse(AppConfig.privacyPolicyUrl),
    );
    if (!opened && context.mounted) AppToast.error(context, failed);
  }
}

import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:voxa/core/config/app_config.dart';
import 'package:voxa/core/config/release_config.dart';
import 'package:voxa/presentation/screens/release_config_error_app.dart';

/// Spec 010 round 2: a release build fails fast without its HTTPS URLs.
void main() {
  test('https URLs pass', () {
    expect(
      releaseUrlProblem(
        apiBaseUrl: 'https://api.voxa.example',
        privacyPolicyUrl: 'https://api.voxa.example/privacy',
      ),
      isNull,
    );
  });

  test('negative control: the default (emulator) configuration is refused', () {
    // What a release build without --dart-define would ship.
    final problem = releaseUrlProblem(
      apiBaseUrl: AppConfig.apiBaseUrl,
      privacyPolicyUrl: AppConfig.privacyPolicyUrl,
    );
    expect(problem, contains('API_BASE_URL must be an https:// URL'));
    expect(problem, contains('PRIVACY_POLICY_URL must be an https:// URL'));
    expect(problem, contains('docs/release.md'));
  });

  test('http, other schemes and junk are refused', () {
    for (final url in [
      'http://api.voxa.example',
      'ftp://api.voxa.example',
      'https://',
      'api.voxa.example',
      '',
    ]) {
      expect(
        releaseUrlProblem(
          apiBaseUrl: url,
          privacyPolicyUrl: 'https://x.example/privacy',
        ),
        isNotNull,
        reason: url,
      );
    }
  });

  testWidgets('the error screen says what is wrong and fits at 200%', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 640);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    tester.platformDispatcher.textScaleFactorTestValue = 2;
    addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
    const problem = 'API_BASE_URL must be an https:// URL. Build with …';
    await tester.pumpWidget(const ReleaseConfigErrorApp(problem: problem));
    expect(find.text(ReleaseConfigErrorApp.title), findsOne);
    expect(find.text(problem), findsOne);
    expect(tester.takeException(), isNull);
  });
}

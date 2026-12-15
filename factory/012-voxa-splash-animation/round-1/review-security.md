VERDICT: PASS

### Findings
None blocking. Checked:
- Router gate (`mobile/lib/core/router/app_router.dart`): `authRedirect` only returns null when `!splashReleased && location == splash`, so it can only hold the user on `/`. It never sends anyone to a protected route, and auth and consent redirects for every other location are unchanged. The router test covers both values of `splashReleased`. `splashReleasedProvider` only goes from false to true, and a later logout still redirects to login.
- `MainActivity.kt`: one channel, `voxa/launch_screen`. Any method other than `gone` gets `notImplemented`. Arguments are ignored and nothing returns data (`success(null)`). The Dart side times out after 1.5 s and swallows errors.
- Dev demo `mobile/lib/dev/main_splash_demo.dart`: it is a separate `main` that throws when `kReleaseMode` is true. Nothing in `lib/` outside `lib/dev` imports it. `dev_isolation_test` checks with a grep that `SPLASH_*`, `timeDilation` and `main_splash_demo` do not appear outside `lib/dev`, and includes a negative control. No Gradle, iOS or pubspec file refers to it. Its `debugPrint` calls print only frame times.
- Log-capture test: it still drives the real login flow and only adds a pump through the splash plus a no-op override of the native launch-screen wait. The assertions are intact. No new logging was added in the splash code.
- `AndroidManifest.xml` is unchanged: no new permissions or exported components. The res/iOS changes contain only colors, styles and the launch screen.

### Low (no action needed)
- `MainActivity.kt` `waiting` list: callbacks that are pending when the activity is destroyed are never answered. Dart's timeout covers this, so it is not a security issue.

### Run / not run
- Ran `flutter test test/logging test/dev test/core/router`: all 36 passed.
- Not run: the full suite, `flutter analyze`, a release build (to check the demo is not in the APK), and anything on a device or on iOS.

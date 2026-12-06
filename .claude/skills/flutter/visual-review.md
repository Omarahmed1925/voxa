# Visual Review Loop (companion to SKILL.md)

Load this for any job that changes `presentation/` (screens, widgets, theme). It defines how screenshots are produced, how reviewers inspect them, and what counts as verified.

**Rule: never claim visual verification without real screenshots.** Reading code is not seeing the UI. If no screenshot of a changed screen exists for this round, say "not visually verified" in build.md or the review, and a UI review cannot PASS.

---

## 1. Required shots per changed screen

Save to `factory/<job-id>/evidence/` (outside the factory: any `evidence/` folder the task names). Name files `<round>-<screen>-<state>-<variant>.png`, e.g. `r1-login-error-light.png`, `r1-home-loaded-dark.png`, `r1-login-default-text200.png`.

| Variant | Required |
|---|---|
| Light theme, main state | Always |
| Dark theme, main state | Always |
| Large text (font scale 2.0), main state | Always (one shot per screen) |
| Each designed state: loading (skeleton), empty, error, success | When the screen has it |
| Tablet / landscape | When the job touches layout for wide screens |

Overflow at small and large sizes is covered by **widget tests**, not screenshots (§4).

## 2. Capturing

Run the app on an emulator or device against the real local backend whenever the screen needs data. Use whichever method below works on the host; record which one in build.md.

**A. adb (simplest, Android emulator or device)**
```bash
adb exec-out screencap -p > factory/<job-id>/evidence/r1-login-default-light.png
adb shell cmd uimode night yes          # dark mode   (night no to revert)
adb shell settings put system font_scale 2.0   # large text (1.0 to revert)
```
Always revert the dark-mode and font-scale settings afterwards.

**B. flutter screenshot (app started with `flutter run`)**
```bash
flutter screenshot --out=factory/<job-id>/evidence/r1-home-loaded-light.png
```

**C. integration_test (repeatable, scripted states)**
```dart
// integration_test/screenshots_test.dart
final binding = IntegrationTestWidgetsFlutterBinding.ensureInitialized();
testWidgets('login screenshots', (tester) async {
  await tester.pumpWidget(const App());          // with fakes for data states
  await binding.convertFlutterSurfaceToImage();   // required on Android
  await tester.pumpAndSettle();
  await binding.takeScreenshot('r1-login-default-light');
});
```
```dart
// test_driver/integration_test.dart
import 'dart:io';
import 'package:integration_test/integration_test_driver_extended.dart';
Future<void> main() => integrationDriver(
  onScreenshot: (name, bytes, [args]) async {
    await File('../factory/<job-id>/evidence/$name.png').writeAsBytes(bytes);
    return true;
  },
);
```
```bash
flutter drive --driver=test_driver/integration_test.dart --target=integration_test/screenshots_test.dart
```
Use C to show states that are hard to reach by hand (error, empty, skeleton), by overriding providers with fakes.

Golden tests (`matchesGoldenFile`) are a good regression net for shared components, but they render with test fonts. They **do not** replace device screenshots for review.

## 3. Builder self-check (one pass, not a loop)

After implementing and before handing off to review:
1. Capture the required shots (§1).
2. Open each one and check the anti-generic list and the 6 screen questions (`ui-system.md` §1, §8): overflow, clipped text, contrast in dark mode, skeleton shape, toast position, spacing rhythm.
3. Fix the obvious issues and re-shoot only what changed.
4. List every screenshot in `evidence/README.md` with a one-line note each, and answer the 6 questions per screen there. build.md links to it, keeping build.md ≤ 60 lines.

One pass only. Anything subtle is the reviewers' job.

## 4. Overflow widget tests (QA, required for changed screens)

```dart
for (final size in const [Size(320, 640), Size(1280, 800)]) {
  for (final scale in const [1.0, 2.0]) {
    testWidgets('LoginScreen fits $size @${scale}x', (tester) async {
      tester.view.physicalSize = size;
      tester.view.devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      await tester.pumpWidget(testApp(
        const LoginScreen(),
        textScaler: TextScaler.linear(scale),
      ));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull); // RenderFlex overflow throws here
    });
  }
}
```

## 5. How reviewers inspect images

- Open every listed screenshot with the Read tool (it renders images). Don't review from build.md descriptions alone.
- For each image, check against `ui-system.md`:
  - hierarchy and the primary action
  - tokens and consistency
  - contrast in the dark shot
  - text at 200%
  - state design (skeleton shape matches content; empty/error have an action)
  - the toast position, if shown
- Cite the file name for every finding, e.g. `r1-home-loaded-dark.png: secondary text on surfaceContainer is low-contrast`. Pair it with file:line when the cause is visible in code.
- Compare with the previous round's shots when reworking; confirm each fix in the new image.
- State exactly which images you opened. If a required shot is missing, that is a blocking finding for reviewer-ui ("no real screenshots for <screen> <variant>"), not a pass by inspection.
- Never describe what a screen "would" look like. Only what the image shows.

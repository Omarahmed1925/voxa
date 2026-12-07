# Visual Review Loop (companion to SKILL.md)

Load this for any job that changes `presentation/` (screens, widgets, theme). It defines how screenshots are produced, how reviewers inspect them, and what counts as verified.

**Rule: never claim visual verification without real screenshots.** Reading code is not seeing the UI. If no screenshot of a changed screen exists for this round, say "not visually verified" in build.md or the review, and a UI review cannot PASS.

---

## 1. Required shots per changed screen

Name files `<round>-<screen>-<state>-<variant>.jpg`, e.g. `r1-login-error-light.jpg`, `r1-home-loaded-dark.jpg`, `r1-login-default-text200.jpg`. Outside the factory, use any `evidence/` folder the task names.

**Storage, size and review set (owner's rules, 2026-12-07):**
- **Never committed.** `factory/*/evidence/` is git-ignored. Shots exist only on this machine, and reviews cite them by filename.
- **Format:** JPEG, at most 720 px wide, quality about 80. Capture as PNG, then run `python factory/tools/evidence_jpeg.py <file-or-folder>`. It converts every PNG it finds and deletes the PNG.
- **`evidence/README.md` is ≤ 30 lines.** Give one line per screen or state group, not one per file, and answer the 6 screen questions briefly.
- **Review set:** build.md lists the **≤ 6 most informative shots** under "Review shots".
  - Together they cover light, dark and 200% text for the changed screens, plus the riskiest new states.
  - Each reviewer opens at most **6 images per round**, and the same applies to each visual-loop iteration.
  - A reviewer who needs a different shot to confirm a defect swaps one out and says which.
- **README screenshots:** the only committed images are 4–6 final shots of the real app in `docs/screenshots/`, each a JPEG at most 720 px wide, used by the root README. A job that visibly changes one of those screens replaces that shot.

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

Whichever method you use, convert right after capturing: `python factory/tools/evidence_jpeg.py factory/<job-id>/evidence`.

Golden tests (`matchesGoldenFile`) are a good regression net for shared components, but they render with test fonts. They **do not** replace device screenshots for review.

## 3. Builder self-check (before the visual loop)

After implementing:
1. Capture the required shots (§1).
2. Open each one and check the anti-generic list and the 6 screen questions (`ui-system.md` §1, §8): overflow, clipped text, contrast in dark mode, skeleton shape, toast position, spacing rhythm.
3. Fix the obvious issues and re-shoot only what changed.
4. Summarise the shots in `evidence/README.md` (≤ 30 lines) and answer the 6 questions per screen there. List the ≤ 6 review shots in build.md (§1), keeping build.md ≤ 60 lines.

The self-check is the builder's own pass. It never replaces the independent visual loop (§3A).

## 3A. Visual loop (mandatory for every UI job)

Implement → run the app → capture real screenshots → an independent reviewer inspects them → fix → repeat, until the screens meet the standard. The orchestrator runs it after the builder's self-check and **before** formal review round 1.

1. **Iteration k.** The builder has captured `v<k>-<screen>-<state>-<variant>.jpg` in `evidence/` (iteration 1 may reuse the self-check shots) and listed the ≤ 6 review shots for this iteration in build.md.
2. **Independent inspection.** The orchestrator spawns a **fresh** reviewer-ui in *visual mode* with output `factory/<job-id>/visual/iter-<k>.md`. It opens the review shots listed in build.md (at most 6), scores the rubric (`ui-system.md` §9) from what the images show, and uses code only to locate the cause of a defect it saw. Its first line is `VISUAL: PASS` or `VISUAL: FIX`, followed by numbered defects (image file, what is wrong, likely `file:line`, the fix). From iteration 2 on, it opens the previous iteration file and confirms or rejects each earlier defect against the new images.
3. **Fix.** On `VISUAL: FIX` the orchestrator resumes the builder (SendMessage) with that file. The builder fixes every listed defect, re-shoots every affected screen as `v<k+1>-…`, notes each fix in `evidence/README.md`, and commits.
4. **Exit.** Stop on `VISUAL: PASS`: score ≥ threshold (85 development, 90 release or design-foundation) with no blocking finding. Then start formal round 1. After **4 iterations** without a pass, set the job to `needs-human` with the latest images and iteration file.

Rules:
- **No approval from source code.** Visual mode cannot PASS without opened images. The ≤ 6 review shots must together cover light, dark and 200% text for the changed screens. A missing or stale image (older than the last fix to that screen) is `VISUAL: FIX`.
- **A fix counts only when a new image shows it.**
- The loop is not a review round. It doesn't count toward the 2-round limit, and the builder is never resumed during a formal round (WAIT FOR ALL is unchanged). Round-1 reviewer-ui is still a fresh, full review of the final images.

## 3B. Design-direction gate (jobs that create or change `DESIGN_SYSTEM.md`)

Such a job is a **design-foundation job**. Before any feature screen is built:
1. Reference research comes first: the **design-researcher** agent writes `factory/<job-id>/design/references.md` (≤ 60 lines), because the builder has no web tools.
2. The builder writes or changes `DESIGN_SYSTEM.md` and the theme tokens, plus a **specimen screen** (type scale, palette in light and dark, spacing, the shared components and their states). It captures the specimen in light, dark and large text, writes `design/direction.md` (≤ 40 lines: the direction, how it uses the references, open choices) and commits. Then it **stops**.
3. The orchestrator shows the owner the direction and the specimen images, and waits. Nothing past the specimen is built until the owner approves.
4. After approval, the builder builds the feature screens on the approved tokens, and the visual loop (§3A) runs.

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

- Open the review shots listed in build.md, at most 6, with the Read tool (it renders images). Don't review from build.md descriptions alone.
- For each image, check against `ui-system.md`:
  - hierarchy and the primary action
  - tokens and consistency
  - contrast in the dark shot
  - text at 200%
  - state design (skeleton shape matches content; empty/error have an action)
  - the toast position, if shown
- Cite the file name for every finding, e.g. `r1-home-loaded-dark.jpg: secondary text on surfaceContainer is low-contrast`. Pair it with file:line when the cause is visible in code.
- Compare with the previous round's shots when reworking; confirm each fix in the new image.
- State exactly which images you opened. If a required shot is missing, that is a blocking finding for reviewer-ui ("no real screenshots for <screen> <variant>"), not a pass by inspection.
- Never describe what a screen "would" look like. Only what the image shows.

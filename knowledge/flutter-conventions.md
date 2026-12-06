# Flutter Conventions Summary

**Scope**: [flutter] — Flutter apps

This is a summary. For detailed guidance, see `.claude/skills/flutter/SKILL.md`.

---

## Toolchain Baseline

- **Pin one Flutter version across local dev and CI**: current baseline is Flutter 3.50.2 (stable) / Dart 3.14.2; bump `.github/workflows/ci.yml`, `README.md`, and `pubspec.yaml` `environment.sdk` together.
  - **Why**: Analyzer and dependency resolution differ between versions; a mismatch makes CI and local results disagree.
  - **Source(s)**: `flutter --version` on the dev host, 2026-12-05 (toolchain, not a web page)
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Import Material from `package:material_ui/material_ui.dart`**, not `package:flutter/material.dart`.
  - **Why**: Material moved out of the framework; the old import is deprecated after v3.47.0-0.0.pre and `flutter analyze` reports it.
  - **Source(s)**: Flutter 3.50.2 analyzer `deprecated_member_use` message, 2026-12-05 (toolchain; official docs page not yet fetched — re-verify in next /improve cycle)
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **After a Flutter upgrade, rebuild Android, not just analyze/test**: new Flutter releases raise the minimum Gradle/AGP; compare `android/` against a fresh `flutter create` template.
  - **Why**: Analyzer and widget tests pass while `assembleDebug` fails on an outdated Gradle wrapper.
  - **Source(s)**: Flutter Gradle plugin error ("Gradle 8.12.0 is lower than Flutter's minimum supported version of 9.3.1"), 2026-12-05
  - **Scope**: [flutter] [android]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use the `-bin` Gradle distribution for app projects** (`distributionUrl=...gradle-<version>-bin.zip` in `android/gradle/wrapper/gradle-wrapper.properties`); `-all` only adds sources/docs.
  - **Why**: `-all` is only useful for IDE navigation into Gradle sources; it is a much larger first download for every dev machine and CI runner with no build benefit (job 002 waited on a slow `-all` download before the first APK build).
  - **Source(s)**: Gradle User Manual, "Gradle Wrapper" (https://docs.gradle.org/current/userguide/gradle_wrapper.html) — not fetched in this change; re-verify in next /improve cycle. Observed on this host 2026-12-05/06.
  - **Scope**: [flutter] [android]
  - **Added**: 2026-12-06
  - **Last verified**: unverified (pending /improve)

---

## Architecture

- **MVVM + Clean Architecture (mandatory)**: Layers: Presentation (UI) → Domain (entities, repos, use cases) ← Data (data sources, repos impl). Domain must not import Flutter or external libraries.
  - **Why**: Testable, maintainable, reusable layers.
  - **Source(s)**: `.claude/skills/flutter/SKILL.md` (Clean Architecture section), verified 2026-12-05
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use cases for every operation**: One `invoke()` method. Never skip the use case layer.
  - **Why**: Testable business logic separate from presentation.
  - **Source(s)**: `.claude/skills/flutter/SKILL.md` (Core Principles), verified 2026-12-05
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Cubit as ViewModel**: Extend Cubit, emit states, hold use cases only. Never stack ViewModel on top of Cubit.
  - **Why**: Single, clear responsibility; easier to test.
  - **Source(s)**: `.claude/skills/flutter/SKILL.md` (Presentation Layer), verified 2026-12-05
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## State Management

- **Use sealed state classes**: Initial, Loading, Success, Error. Add Empty for collections.
  - **Why**: Type-safe; pattern matching works; all states explicit.
  - **Source(s)**: `.claude/skills/flutter/SKILL.md` (States, Cubit Default), verified 2026-12-05
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Emit only on meaningful change**: Don't emit if data hasn't changed.
  - **Why**: Reduces unnecessary rebuilds.
  - **Source(s)**: Flutter Performance Best Practices, verified 2026-12-05
  - **Scope**: [flutter] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## UI & Widgets

- **Screens contain no business logic**: Only rendering and forwarding user actions to ViewModel.
  - **Why**: Testable; reusable; easy to change UI without affecting business logic.
  - **Source(s)**: `.claude/skills/flutter/SKILL.md` (Screens), verified 2026-12-05
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use BlocBuilder for rendering, BlocListener for side effects**: Listener for dialogs, toasts (`AppToast`), navigation.
  - **Why**: Separates rendering from effects; clearer code.
  - **Source(s)**: `.claude/skills/flutter/SKILL.md` (Screens), verified 2026-12-05
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Extract widgets when repeated or complex**: Follow one-file-per-widget for significant widgets.
  - **Why**: Easier to test, reuse, maintain.
  - **Source(s)**: `.claude/skills/flutter/SKILL.md` (Widget Decomposition), verified 2026-12-05
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Use design tokens for colors, typography, spacing**: Never hardcode hex values or TextStyles in widgets.
  - **Why**: Consistent design; easy to change globally.
  - **Source(s)**: `.claude/skills/flutter/SKILL.md` (Design System), verified 2026-12-05
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Loading = skeletons shaped like the final layout, not a page spinner**: any screen, list or section that loads data shows a skeleton (default: `skeletonizer` 3.x, colors from the theme for light and dark). Spinners only inside buttons and short inline actions.
  - **Why**: Showing structure immediately reads as progress and avoids an empty-looking screen; theme-derived colors keep dark mode correct.
  - **Source(s)**:
    - Apple HIG, Loading (https://developer.apple.com/design/human-interface-guidelines/loading): "Show something as soon as possible… consider showing placeholder text, graphics, or animations as content loads"
    - skeletonizer 3.0.0 on pub.dev (https://pub.dev/packages/skeletonizer) and its CHANGELOG: `SkeletonizerConfigData` is no longer a ThemeExtension, and the default follows the platform brightness, so pass the theme's brightness
    - All read 2026-12-06; compile probe on Flutter 3.50.2 + material_ui 1.12.0 passed.
    - The "no page spinner" part is a project rule set by the owner on 2026-12-06.
  - **Scope**: [flutter] [ui]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06

- **Feedback via one top `AppToast`, never default SnackBars; critical decisions use a dialog**: top, below the safe area, themed semantic colors, swipe-dismiss, 4s auto-dismiss (longer with an action), one visible at a time (a new one replaces it; owner's choice 2026-12-06), screen-reader announcement via `SemanticsService.sendAnnouncement`. No `showSnackBar` in feature code.
  - **Why**: One consistent, accessible, themeable feedback surface.
    - M3 ranks dialogs "High priority… block app usage until the user takes a dialog action", and snackbars "Low priority".
    - `SemanticsService.announce` is deprecated in Flutter 3.50 in favor of `sendAnnouncement`.
  - **Source(s)**:
    - M3 Snackbar guidelines (https://m3.material.io/components/snackbar/guidelines), read 2026-12-06 in a rendered browser.
    - Flutter 3.50.2 SDK `semantics_service.dart`.
    - Toast package evaluation: toastification 3.2.2 on pub.dev, decision in `.claude/skills/flutter/ui-system.md` §6.
  - **Deliberate deviation from M3**: M3 places snackbars "towards the bottom of the screen", says "Consecutive snackbars must appear one at a time", and keeps snackbars with actions on screen until dismissed. Top placement, up to 2 at once, and auto-dismiss with an action are the project owner's choices (2026-12-06), not M3 guidance.
  - **Scope**: [flutter] [ui]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06

- **Motion from tokens, purposeful, and reduced on request**: durations short 150 / medium 250 / long 400ms (= M3 `Durations.short3/medium1/medium4`), M3 `Easing` curves, page transitions set once (animations package), no duration/curve literals in widgets. Reduce motion when `MediaQuery.disableAnimationsOf(context) || MediaQuery.reduceMotionOf(context)`.
  - **Why**:
    - Consistent motion reads as one product.
    - Apple HIG: "Add motion purposefully… Don't add motion for the sake of adding motion" and "Make motion optional".
    - Android's remove-animations setting sets `disableAnimations`. iOS Reduce Motion is exposed separately and does not set `disableAnimations`, so checking only one flag misses iOS users.
    - Neither the `animations` package nor `flutter_animate` checks these flags itself.
  - **Source(s)**:
    - Apple HIG Motion (https://developer.apple.com/design/human-interface-guidelines/motion) and Accessibility (https://developer.apple.com/design/human-interface-guidelines/accessibility: "ensure your app… responds by reducing automatic and repetitive animations").
    - Flutter API MediaQueryData.disableAnimations (https://api.flutter.dev/flutter/widgets/MediaQueryData/disableAnimations.html).
    - Flutter Durations class (https://api.flutter.dev/flutter/material/Durations-class.html).
    - material_ui 1.12.0 `motion_defaults_m3.g.dart`.
    - All read 2026-12-06.
  - **Scope**: [flutter] [ui]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06

- **Touch targets ≥ 48×48dp (iOS ≥ 44×44pt)**
  - **Why**: Smaller targets are hard to hit for many users and for assistive input.
  - **Source(s)**:
    - M3 Accessibility designing (https://m3.material.io/foundations/designing/structure): "consider making touch targets at least 48 x 48dp".
    - Apple HIG Accessibility: iOS default control size "44x44 pt".
    - Both read 2026-12-06.
  - **Scope**: [flutter] [ui]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06

---

## Performance

- **App startup**: Pre-warm Dart VM, lazy-load features, avoid heavy init in main().
  - **Why**: Users notice slow startup; impacts retention.
  - **Source(s)**: Flutter Docs: Measuring Performance (https://flutter.dev/docs/perf), verified 2026-12-05
  - **Scope**: [flutter] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Jank prevention**: Keep frame work <16.67ms (60 FPS) or <8.33ms (120 FPS). Use shouldRebuild() to minimize rebuilds.
  - **Why**: Visible jank degrades UX.
  - **Source(s)**: Flutter Rendering Performance (https://flutter.dev/docs/perf/rendering), verified 2026-12-05
  - **Scope**: [flutter] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **Image optimization**: Use CachedNetworkImage; serve optimal size per device; prefer WebP.
  - **Why**: Reduces bandwidth, speeds up loading.
  - **Source(s)**: Flutter Best Practices, verified 2026-12-05
  - **Scope**: [flutter] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

- **List virtualization**: Use ListView.builder (lazy load) instead of ListView (all at once).
  - **Why**: Prevents loading thousands of items at once; keeps memory bounded.
  - **Source(s)**: Flutter ListView Performance (https://flutter.dev/docs/perf/rendering), verified 2026-12-05
  - **Scope**: [flutter] [performance]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

---

## Logging & Log-Safety Tests

- **Capture app log output in tests through `debugPrint` and a `print` zone, using the production construction**: Save `debugPrint`, replace it with a collector, and restore it in `tearDown`. Run the code under test inside `runZoned(..., zoneSpecification: ZoneSpecification(print: ...))`. Build the object under test exactly as production builds it, with no injected logger or printer, so the test captures the production logging branch. The docs do not say that `dart:developer` `log()` passes through either hook, so do not assume it is captured. Apply the security.md rule: error paths, a non-vacuous assertion and a negative control.
  - **Why**: A test that injects its own printer verifies the test branch, not the code that ships.
  - **Source(s)**: DebugPrintCallback: "can be replaced by setting the debugPrint variable to a new implementation" (https://api.flutter.dev/flutter/foundation/DebugPrintCallback.html). ZoneSpecification `print`: "A custom Zone.print implementation for a new zone" (https://api.dart.dev/stable/dart-async/ZoneSpecification-class.html). runZoned (https://api.dart.dev/stable/dart-async/runZoned.html). dart:developer log (https://api.dart.dev/stable/dart-developer/log.html). All verified 2026-12-06
  - **Scope**: [flutter] [security] [testing]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06

- **dio `LogInterceptor` logs headers by default. Turn header and body logging off on any client that carries credentials**: Set `requestHeader: false`, `responseHeader: false`, `requestBody: false` and `responseBody: false`, or redact `Authorization` and `Set-Cookie` in a custom `logPrint`. Add the interceptor last. Cover login, token refresh and an error response with the capture test above.
  - **Why**: The constructor defaults are `requestHeader = true` and `responseHeader = true`, so `Authorization: Bearer ...` is printed. When body logging is enabled, bodies carry passwords and tokens.
  - **Source(s)**: dio LogInterceptor, constructor defaults and "It should be the last interceptor added" (https://pub.dev/documentation/dio/latest/dio/LogInterceptor-class.html), verified 2026-12-06
  - **Scope**: [flutter] [security]
  - **Added**: 2026-12-06
  - **Last verified**: 2026-12-06

---

## Naming

- **Files**: snake_case (e.g., `user_view_model.dart`)
- **Classes**: PascalCase (e.g., `UserViewModel`)
- **Suffixes**: `_dto`, `_mapper`, `_impl`, `_repo`, `_repo_impl`, `_use_case`, `_view_model`, `_states`, `_screen`, `_item`, `_widget`
  - **Why**: Consistency; type easily discernible from name.
  - **Source(s)**: `.claude/skills/flutter/SKILL.md` (Naming & Formatting), verified 2026-12-05
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

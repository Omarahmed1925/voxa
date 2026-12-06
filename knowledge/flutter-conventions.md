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

- **Use BlocBuilder for rendering, BlocListener for side effects**: Listener for dialogs, snackbars, navigation.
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

## Naming

- **Files**: snake_case (e.g., `user_view_model.dart`)
- **Classes**: PascalCase (e.g., `UserViewModel`)
- **Suffixes**: `_dto`, `_mapper`, `_impl`, `_repo`, `_repo_impl`, `_use_case`, `_view_model`, `_states`, `_screen`, `_item`, `_widget`
  - **Why**: Consistency; type easily discernible from name.
  - **Source(s)**: `.claude/skills/flutter/SKILL.md` (Naming & Formatting), verified 2026-12-05
  - **Scope**: [flutter]
  - **Added**: 2026-12-05
  - **Last verified**: 2026-12-05

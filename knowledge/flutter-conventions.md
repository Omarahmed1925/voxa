# Flutter Conventions Summary

**Scope**: [flutter] — Flutter apps

This is a summary. For detailed guidance, see `.claude/skills/flutter/SKILL.md`.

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

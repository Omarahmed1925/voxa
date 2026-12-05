# Flutter Skill: MVVM + Clean Architecture Conventions

**This is the flutterSkill.md content, now in `.claude/skills/flutter/SKILL.md` for consistency.**

Read this file fully before implementing any Flutter feature. It encodes one developer's engineering style. Reproduce the style, not any specific app.

(Full content copied from flutterSkill.md — see that file for the complete reference.)

---

## Reference Code Policy

All code snippets in this file are illustrative references, not templates to copy literally.

Follow the demonstrated architectural patterns, dependency relationships, naming conventions, and separation of concerns.

Adapt class names, methods, parameters, entities, states, and implementations to the actual project requirements.

Never create example classes or features unless they are explicitly required by the current task.

Architectural rules are mandatory where specified. Example implementations are not.

---

## 1. Stack Policy (read first)

**Default architecture ≠ mandatory technology stack.**

| Element | Status |
|---|---|
| MVVM + Clean Architecture (layers, dependency direction) | **Mandatory** |
| Use cases for every repository operation | **Mandatory** |
| Top-level folder structure (§3) | **Default for new projects**; adapt incrementally in existing ones |
| Cubit as ViewModel | Preferred default, replaceable |
| Dio + Retrofit | Preferred default, replaceable |
| GetIt + Injectable | Preferred default, replaceable |

Rules:
- **New project:** use the full default stack and structure.
- **Existing project:** inspect `pubspec.yaml` and `lib/` first. Use its state management, networking, DI, routing, and folder layout. Never add a competing library or reorganize folders to match this file. Apply the *responsibilities* in this file using the project's own tools.
- If a needed architectural boundary is missing (e.g., no domain layer for the feature), add only that boundary, with minimal disruption.
- Add a dependency only when the task needs it.

---

## 2. Core Principles

1. Presentation → Domain ← Data. Domain depends on nothing (no Flutter UI, Dio, Retrofit, DTOs, Hive, or state libraries).
2. UI widgets render state and forward user actions. No business logic, no API calls, no DTOs.
3. The ViewModel (Cubit/Notifier/etc.) holds screen data and orchestrates use cases. It is one class: never stack a ViewModel on top of a Cubit.
4. Every repository operation is exposed through a **use case**: one class, one operation, one `invoke()` method. Straight pass-through use cases are intentional here. Add no logic beyond what the operation needs, and no extra wrappers.
5. Transport models (DTOs) stop at the `api/` layer. Entities are what the rest of the app sees. Conversion happens through mapper extensions.
6. Depend on abstractions: ViewModels get use cases, use cases get abstract repositories, repository impls get abstract data sources.
7. Create files only when needed. No empty folders, no placeholder implementations, no unused generated files.

---

[Full content continues as in flutterSkill.md...]

See the flutterSkill.md file or `.claude/skills/flutter/SKILL.md` for the complete reference.

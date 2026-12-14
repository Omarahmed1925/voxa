# Flutter coding style (as built and reviewed in Voxa)

The conventions the Voxa mobile app (`mobile/`) follows, written as rules for the next Flutter project.
Every rule here passed 10 rounds of code, performance, security and UI review. Each one points to
a real file, so you can copy the pattern.

Stack: Flutter stable, Dart 3 (`sdk: ^3.14.0`), Riverpod 3 (`flutter_riverpod`), go_router, dio,
`flutter_secure_storage`. Material comes from `package:material_ui/material_ui.dart`.

---

## 1. Project structure (Clean Architecture, MVVM)

```
lib/
  main.dart, app.dart        entry point (release-config guard) and MaterialApp.router
  core/                      cross-cutting, no feature logic
    auth/ config/ di/ error/ router/ storage/ theme/ util/ validation/
  domain/                    pure Dart: no Flutter, no dio, no JSON
    models/  repositories/ (abstract)  use_cases/  voice/ (ports)
  data/                      talks to the outside world
    api/ (dio, interceptors, endpoints, SSE parser)  data_sources/ (interface + _impl)
    dto/  mappers/  repositories/ (_impl)  images/  voice/ (plugin adapters)
  presentation/
    providers/ (view models)  screens/  <feature>/ (screen-specific widgets)
  widgets/                   every widget reused by 2+ screens (AppButton, AppToast, StateView...)
  dev/                       specimen and demo entry points; never imported by main.dart (a test enforces it)
```

**Call chain:** Screen → ViewModel (Notifier) → UseCase → Repo (abstract, domain) → RepoImpl →
RemoteDataSource (interface) → DataSourceImpl → `WebServices` (dio) → backend.

- **Domain is pure.** Models are immutable classes with `const` constructors. Repositories are
  `abstract class` with doc comments that say which `AppException` codes they throw
  (`domain/repositories/conversation_repo.dart`).
- **Each use case is one class with one `invoke` method** and named, required dependencies
  (`domain/use_cases/agree_to_ai_use_case.dart`). Keep them even when they only delegate: they are
  the seam the view models depend on.
- **A data source always has an interface plus an `_impl` file.** Tests replace the interface with
  a fake (`test/helpers/fakes.dart`), never with a mocking library.
- **The app never talks to the AI provider directly.** Only the backend holds keys and model IDs.
  `test/dev/no_ai_provider_test.dart` scans `lib/`, `android/`, `ios/` and `web/` for provider
  hosts, model IDs and key patterns.

## 2. Naming

| Thing | Pattern | Example |
|---|---|---|
| Files | `snake_case.dart`, one public type per file | `conversation_repo_impl.dart` |
| Repos | `XRepo` / `XRepoImpl` | `ChatRepo`, `ChatRepoImpl` |
| Data sources | `XRemoteDataSource` / `XRemoteDataSourceImpl` | |
| DTOs | `XDto`, `XRequestDto`, `XResponseDto` | `RenameConversationRequestDto` |
| Mappers | `extension XMapper on XDto { X toX() }` | `ConversationMapper` |
| Use cases | `VerbNounUseCase` with `invoke(...)` | `ListConversationsUseCase` |
| View models | `XViewModel extends (Async)Notifier<XState>`, provider `xProvider` | `ConversationsViewModel` |
| Providers | `lowerCamel` + `Provider` suffix, all declared in `core/di/providers.dart` | `chatRepoProvider` |
| Shared widgets | `App` prefix | `AppButton`, `AppDialog`, `AppToast` |
| Tokens | `abstract final class AppX` with `static const` | `AppSpacing.lg` |
| Routes | constants plus path builders in `AppRoutes`; route strings appear only there | `AppRoutes.chatPath(id)` |

## 3. Lint and format (`analysis_options.yaml`)

`flutter_lints` plus: `always_use_package_imports`, `prefer_single_quotes`, `prefer_final_locals`,
`prefer_const_constructors`, `unawaited_futures`.

- The CI gate and pre-commit check is `dart format --set-exit-if-changed . && flutter analyze --fatal-infos && flutter test`.
- Imports are always `package:voxa/...`, never relative (tests may import `../helpers/...`).
- Use `unawaited(...)` explicitly for fire-and-forget calls. A future without `await` and without
  `unawaited` fails analysis.

## 4. Dart style

- **Sealed classes for closed sets of outcomes and failures,** handled with exhaustive `switch`
  expressions. Examples: `sealed class AppException` (`core/error/app_exception.dart`) and
  `sealed class MutationResult` with `MutationDone / Gone / Invalid / Failed / Skipped`
  (`presentation/providers/conversations_view_model.dart`). The screen switches on the result and
  picks a toast or a field error.
- **Hand-written immutable state:** `final` fields, a `const` constructor, and a `copyWith`.
  Derived values are getters (`bool get pagedThrough`). No code generation (no freezed, no
  json_serializable).
- **DTOs have nullable fields. Mappers validate** and throw `ServerException.invalidResponse()`
  when a required field is missing or a date doesn't parse. Domain models are non-null.
- **Collection literals with `for` / `if`** for merges and dedupe:
  `[...s.items, for (final c in page.items) if (known.add(c.id)) c]`.
- **Short members use the arrow syntax.** Delegating methods are one-liners.
- **Doc comments (`///`) explain *why* and the contract** (what is thrown, what is never logged,
  which spec item it implements), not what the code obviously does. Reference spec ids
  (`spec 010 AC5`) and design sections (`ui-system.md §4A`) where they explain a choice.

## 5. Errors

- **Translate once, below the repositories.** `apiCall()` (`data/api/api_call.dart`) wraps every
  dio call, and `ErrorInterceptor` maps a `DioException` into an `AppException`. Layers above only
  ever see `AppException` subtypes: `ServerException`, `NetworkException`, and so on.
- **`message` is always safe to show** (human copy, never "Error 500" or "backend").
  **`toString()` never includes `message`:** it reaches device logs through dio's `LogInterceptor`,
  and a backend message may echo user input.
- **Branch on the backend error `code`, never on message text** (`ApiErrorCodes`). Structured extras
  live on the exception: `retryAfterSeconds`, `resetsAt`, `limitKind`.

## 6. State management (Riverpod 3)

- **One `AsyncNotifier` per screen-level feature.** `build()` loads the first data. Mutations are
  methods that return a typed result for the screen to present.
- **Guard every async continuation** with `if (!ref.mounted) return;`, plus a generation counter
  when a refresh can overlap with an older request (`_generation` in `ConversationsViewModel`).
  A stale page must never be appended to fresh data.
- **Optimistic updates roll back on failure**, and a duplicate in-flight action returns `Skipped`
  instead of firing twice.
- **Refresh keeps the data on screen.** Pull-to-refresh keeps the rows and returns `false` on
  failure (the screen shows a toast). Only "Retry" after a full-screen error goes back to the
  skeleton.
- **Watch narrowly.** High-frequency state (speech partials, streams, timers) is read with
  `ref.watch(p.select((v) => (v.phase, v.unavailable)))`. Job 005 was reworked because a whole
  screen rebuilt on every partial transcript. Put animated pieces in their own widget with a
  `RepaintBoundary`.
- **DI lives only in `core/di/providers.dart`.** Plain `Provider`s wire data source → repo → use
  case with `ref.watch`. Time comes from `clockProvider`, so tests fix the clock.

## 7. Networking

- `dio` with interceptors: `AuthInterceptor` (bearer token, single-flight refresh through a separate
  `refreshDio`, session-expired event), `ErrorInterceptor`, and `StreamErrorBodyInterceptor`
  (reads error bodies of streamed responses).
- **Streaming uses SSE** through `data/api/sse_parser.dart`, which emits typed `ChatStreamEvent`s.
  Each send carries a `clientMessageId` (`core/util/client_message_id.dart`), so retries are idempotent.
- **Tokens:** `flutter_secure_storage` behind a `TokenStorage` interface, plus an in-memory cache
  (`CachedTokenStorage`). The Android backup rules exclude them.
- **Release config guard:** `core/config/release_config.dart` checks the `--dart-define` URLs.
  Release builds refuse non-https URLs and show `ReleaseConfigErrorApp` instead of starting.
  `tool/check_manifest.dart` asserts the release manifest.

## 8. Widgets and screens

- **Use widget classes, not helper methods that return widgets.** Split a screen into private
  `_Section` widgets in the same file. Anything used by 2+ screens moves to `lib/widgets/`.
- **No literals in widgets:** colors come from `Theme.of(context).colorScheme` or the
  `StatusColors`/`ToastColors` extensions; text styles from `TextTheme` roles (variants via
  `copyWith(color:)`); sizes from `AppSpacing`/`AppRadius`/`AppSizes`/`AppElevation`; durations and
  curves from `AppMotion`. Reviewers treat a hard-coded value as a blocking finding.
- **One state switcher:** `AsyncStateSwitcher` shows nothing for 200 ms, then a skeleton, then data,
  `StateView.empty` or `StateView.error`. There are no page-level spinners and no raw `SnackBar`s:
  feedback goes through `AppToast`.
- **Accessibility is part of the widget:** `Semantics` labels, custom semantics actions for
  row menus, announcements (polite for success, assertive for errors), 48dp targets,
  `AppMotion.reduced(context)` respected.
- **Responsive by constraints:** `WidthClass` breakpoints (compact < 600, medium < 840, expanded),
  content capped at 680 (forms at 480), `MediaQuery.sizeOf`/`textScalerOf` rather than `.of`.
- **Navigation** uses `context.go/push(AppRoutes.x)` only. Redirects (auth, AI consent) live in
  `core/router/app_router.dart`.

## 9. Testing

- **Layout mirrors `lib/`:** `test/core`, `test/data`, `test/domain`, `test/presentation`,
  `test/widgets`, plus `test/logging`, `test/release` and `test/dev` for cross-cutting guards.
- **Fakes, not mocks:** `test/helpers/fakes.dart` and `*_fakes.dart` implement the data-source
  interfaces with in-memory behaviour and failure switches. Harnesses (`app_harness.dart`,
  `widget_harness.dart`) pump real view models with `ProviderContainer(overrides: [...])`.
- **Pump helpers take a test matrix:** `pumpHome(tester, textScale: 2.0, dark: true,
  reduceMotion: true)`. Overflow tests run at 320 and 1280 dp, text 1.0 and 2.0, light and dark.
- **Guard tests encode the rules:**
  - palette contrast (`app_palette_contrast_test.dart`);
  - the app never names the AI provider;
  - `main.dart` never imports `dev/`;
  - release config and manifest;
  - log capture (`test/logging/*`), which plants sentinel strings and asserts they never appear in
    the debug logs.
- **Each test proves the behaviour, not the mock.** A test that would still pass without the fix
  is a defect: jobs 004 and 007 were reworked for exactly that.

## 10. Packages policy

- Prefer the SDK and flutter.dev packages. Every added package is justified in `DESIGN_SYSTEM.md`
  §10 or the pubspec comment: why it's needed, its publisher, its transitive dependencies and its
  permissions.
- Fonts are bundled assets with their OFL licence registered in `LicenseRegistry`, not
  `google_fonts` at runtime.
- Pin with `^` and commit `pubspec.lock`. Re-check plugin versions that raise `compileSdk`
  (`permission_handler` 13 needs 37) before a release.

## 11. Backend companion conventions (Spring Boot, `backend/`)

The Flutter app is only as safe as its API. These held across all jobs:

- **Package by feature** (`auth`, `conversation`, `message`, `image`, `usage`, `report`, `consent`,
  ...) plus `common`, `config` and `security`.
- **Flyway migrations** `V<n>__name.sql` are never edited after merge, because checksums are
  checked. Every table is tested on real Postgres (Testcontainers) from the first migration.
- **One error body shape** `{code, message}`, and the client branches on `code`. Foreign ids get
  404, not 403.
- **No content, PII, tokens or keys in logs,** proven by real-stack log-capture tests.
- **`docs/openapi.yaml` is kept in sync** by `OpenApiSyncTest` against the live `/v3/api-docs`.

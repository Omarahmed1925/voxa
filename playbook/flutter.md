# Flutter coding style

These conventions are for production Flutter apps that talk to a backend API. They passed
repeated code, performance, security, UX and UI reviews. Replace `app` with your package name.

Default stack: Flutter stable, Dart 3, Riverpod, go_router, dio, flutter_secure_storage.

---

## 1. Structure: Clean Architecture + MVVM

```
lib/
  main.dart, app.dart     entry point (config guard) and MaterialApp.router
  core/                   cross-cutting only: auth/ config/ di/ error/ router/ storage/ theme/ util/ validation/
  domain/                 pure Dart (no Flutter, no dio, no JSON)
    models/  repositories/ (abstract)  use_cases/  <ports for device services>
  data/
    api/ (dio factory, interceptors, endpoints, stream parsers)
    data_sources/ (interface + _impl)  dto/  mappers/  repositories/ (_impl)  <plugin adapters>
  presentation/
    providers/ (view models)  screens/  <feature>/ (widgets used by one feature)
  widgets/                every widget used by 2+ screens
  dev/                    specimen and demo entry points; never imported by main.dart (test it)
```

**Call chain:** Screen → ViewModel → UseCase → Repo (abstract) → RepoImpl → RemoteDataSource
(interface) → DataSourceImpl → API client → backend.

- **Domain is pure:** immutable models with `const` constructors. Repositories are abstract classes
  whose doc comments say which failures they throw.
- **One use case = one class with one `invoke`** and named required dependencies. Keep it even when
  it only delegates: it is the seam view models depend on and tests replace.
- **Every data source has an interface and an `_impl`.** Tests swap in hand-written fakes.
- **Plugins sit behind ports.** Speech, TTS, permissions and preferences get a domain interface
  with an adapter in `data/`, so view models never import a plugin.
- **The client never calls paid third-party APIs directly.** Keys and model IDs stay on the server,
  and a test scans `lib/` and the native folders for provider hosts and key patterns.

## 2. Naming

| Thing | Pattern |
|---|---|
| Files | `snake_case.dart`, one public type per file |
| Repos | `XRepo` / `XRepoImpl` |
| Data sources | `XRemoteDataSource` / `XRemoteDataSourceImpl` |
| DTOs | `XDto`, `XRequestDto`, `XResponseDto` |
| Mappers | `extension XMapper on XDto { X toX() }` |
| Use cases | `VerbNounUseCase` with `invoke(...)` |
| View models | `XViewModel extends (Async)Notifier<XState>`, exposed as `xProvider` |
| Providers | lowerCamel plus a `Provider` suffix, all in `core/di/providers.dart` |
| Shared widgets | an app prefix: `AppButton`, `AppDialog`, `AppToast` |
| Tokens | `abstract final class AppSpacing { static const double lg = 16; }` |
| Routes | constants plus path builders in one `AppRoutes` class; route strings appear nowhere else |

## 3. Lint and format

`analysis_options.yaml`: `flutter_lints` plus these rules:

```yaml
linter:
  rules:
    always_use_package_imports: true
    prefer_single_quotes: true
    prefer_final_locals: true
    prefer_const_constructors: true
    unawaited_futures: true
```

- The gate, locally and in CI: `dart format --set-exit-if-changed . && flutter analyze --fatal-infos && flutter test`.
- Use package imports everywhere in `lib/`; tests may import their own helpers relatively.
- Fire-and-forget calls need an explicit `unawaited(...)`.

## 4. Dart style

- **Use sealed classes for closed sets** (failures, mutation outcomes, stream events) and handle
  them with exhaustive `switch` expressions. A view-model method returns a sealed result
  (`Done / Gone / Invalid / Failed / Skipped`), and the screen maps it to a toast or a field error.
- **Hand-write immutable state:** final fields, a const constructor, `copyWith`, and getters for
  derived values. Avoid code generation unless the model count justifies it.
- **DTO fields are nullable; mappers validate.** A missing field or a bad date throws an
  `invalidResponse` failure. Domain models are non-null.
- **Merge and dedupe with collection `for` / `if`:**
  `[...old, for (final x in page) if (seen.add(x.id)) x]`.
- **Use arrow syntax for one-line members and delegations.**
- **Doc comments (`///`) explain the contract and the why:** what is thrown, what must never be
  logged, which requirement a choice serves. Don't narrate the obvious.

## 5. Errors

- **Translate once, below the repositories.** One `apiCall()` wrapper plus an error interceptor
  map transport errors into a sealed `AppException` hierarchy (`ServerException`,
  `NetworkException`, …). Nothing above the data layer sees dio types.
- **`message` is always human and safe to display.** Never show status codes or "backend".
- **`toString()` never includes `message`.** HTTP log interceptors print exceptions, and server
  messages can echo user input. Print the type and status only.
- **Branch on a server error `code`, never on message text.** Structured extras (retry-after,
  reset time, limit kind) are typed fields on the exception.

## 6. State (Riverpod)

- **One `AsyncNotifier` per screen-level feature.** `build()` loads the first data; mutations are
  methods returning typed results.
- **Guard every await** with `if (!ref.mounted) return;`. When refreshes can overlap, add a
  generation counter so a stale response never overwrites or appends to newer data.
- **Make updates optimistic with rollback.** A duplicate in-flight action returns `Skipped`
  instead of firing twice.
- **Refresh keeps the data visible:** pull-to-refresh failure leaves the rows and shows a toast.
  Only a full-screen error's Retry goes back to the skeleton.
- **Watch narrowly.** High-frequency state (stream chunks, partial speech results, timers) is
  watched with `select` on the fields a widget needs, never whole. Isolate animated pieces in their
  own widget with a `RepaintBoundary`.
- **All wiring lives in one DI file.** Inject time through a `clockProvider` so tests can fix it.

## 7. Networking and storage

- **dio interceptors:**
  - **auth:** adds the bearer token and does a single-flight refresh on a separate client;
    refresh failure emits a session-expired event;
  - **error mapping;**
  - **error bodies on streamed responses.**
- **Streaming (SSE or chunked)** goes through a small parser that emits typed events. Every send
  carries a client-generated id so retries are idempotent.
- **Tokens** live in secure storage behind an interface, with an in-memory cache. Exclude secure
  storage from platform backups.
- **Release config guard:** base URLs come from `--dart-define`. A release build refuses non-https
  or missing URLs and shows a config-error screen instead of starting. A tool or test asserts the
  release manifest (permissions, cleartext, queries).

## 8. Widgets and screens

- **Use widget classes, not methods that return widgets.** Split screens into private widgets in
  the same file, and promote anything used twice to `lib/widgets/`.
- **No literals in widgets:**
  - colors from `colorScheme` or `ThemeExtension`s;
  - text from `TextTheme` roles (`copyWith(color:)` for variants);
  - spacing, radius, sizes and elevation from token classes;
  - durations and curves from a motion extension.

  Treat a hard-coded value as a defect.
- **One async state switcher per screen:** a short delay, then a skeleton, then the data, the empty
  state or the error state. No page-level spinners and no raw SnackBars; feedback goes through one
  toast component.
- **Accessibility lives in the widget:**
  - semantics labels, plus custom semantics actions for gesture-only actions;
  - live-region announcements (polite for success, assertive for errors);
  - targets of at least 48dp;
  - reduced motion respected.
- **Lay out by constraints, not devices.** Use width classes (compact < 600, medium < 840,
  expanded), cap content width on large screens, and use `MediaQuery.sizeOf`/`textScalerOf`
  instead of `MediaQuery.of`.
- **Navigation goes through `AppRoutes` only.** Guards (auth, consent, onboarding) are redirects in
  the router.

## 9. Testing

- **Mirror `lib/`** under `test/`, plus folders for cross-cutting guards (`logging/`, `release/`, `dev/`).
- **Use fakes, not mocks.** Hand-written fakes implement the data-source interfaces, with
  in-memory behaviour and failure switches. Harnesses pump real view models with
  `ProviderContainer(overrides: [...])`.
- **Pump helpers take a matrix:** `pumpScreen(tester, textScale: 2.0, dark: true, reduceMotion: true)`.
  Overflow tests cover 320 and 1280 dp, text 1.0 and 2.0, light and dark.
- **Encode rules as guard tests:**
  - theme contrast (AA) in both themes;
  - no third-party provider keys or hosts in the client;
  - dev entry points not imported by `main.dart`;
  - release config and manifest;
  - log capture: plant sentinel strings and assert they never appear in debug logs.
- **A test must fail without the fix.** If it passes against a mock that skips the real path, it
  proves nothing.

## 10. Packages

- Prefer the SDK and first-party (flutter.dev / dart.dev) packages. Justify every addition: why it's
  needed, its publisher, its transitive dependencies and its permissions.
- Bundle fonts as assets and register their licences with `LicenseRegistry`; don't fetch fonts at
  runtime.
- Use `^` constraints and commit the lockfile. Before a release, re-check plugins that raise
  `compileSdk` or the minimum OS.

## 11. Animated splash: implementation pattern

- **Use one `AnimationController` for the whole timeline,** with each phase an `Interval` over it,
  drawn by a single `CustomPainter`. Prefer that over several controllers or `flutter_animate`
  chains. Use a video or Lottie file only when the art truly can't be drawn in code, and justify
  the package.
  - **Painter:** the painter takes the controller as its `repaint:` listenable, so nothing rebuilds
    per frame.
  - **Reuse:** precompute paths and amplitudes once. Avoid `saveLayer`, `Opacity` over large areas,
    and blur.
- **Wordmark:** a normal `Text` in the theme's display style, revealed with a clip
  (`ClipRect`/`CustomClipper` driven by the controller). Don't lay out text on every frame or
  convert it to paths.
- **Router join:** a small `splashReleasedProvider` (or similar) that the router's redirect checks,
  together with the auth state. The splash route is left only when both the animation and the
  session check are done. It must not bypass auth or consent redirects.
- **Native hand-off on Android 12+:**
  - In `MainActivity`, call `installSplashScreen()`/`setOnExitAnimationListener` and remove the
    splash view with no animation.
  - Tell Dart over a `MethodChannel` that it's gone. Dart starts the controller on that signal or
    after a timeout (about 1.5 s), whichever comes first.
  - Other platforms and tests start immediately.
- **Launch resources:** keep `colors.xml` (plus `values-night`), `values-v31` styles
  (`windowSplashScreenBackground`, an animated or static icon) and the iOS storyboard plus named
  color sets in sync with the theme tokens. A test parses them and compares them with the palette.
- **Lifecycle:** dispose the controller. Skip or shorten the animation with `AppMotion.reduced`.
  Wrap the stage in a `RepaintBoundary`.
- **Tests:** drive the controller with `tester.pump(duration)` to each phase's key frame, and cover
  the join cases (ready early, ready late, error, reduced motion, tap-skip doesn't navigate).
  Include an overflow matrix for the hold and error states. Add a dev-only demo entry with
  `--dart-define` time controls for screenshots, and a test that `main.dart` never imports it.
- **Hygiene after capturing evidence:** reinstall the real app build on the emulator, stop every
  `flutter run`, and reset font scale, night mode and animation scales. A demo build left
  installed can keep calling the backend and confuse the next person who opens the app.

## 12. Backend contract the app relies on

- One error body shape, `{code, message}`; the client branches on `code`.
- Return 404 (not 403) for resources owned by someone else.
- Cursor or page pagination with `hasNext`; the client dedupes by id.
- Idempotency keys on writes the client may retry.
- No content, PII, tokens or keys in logs, proven by real-stack log-capture tests.
- An OpenAPI document kept in sync by a test against the live spec.

# Flutter UI/UX System (companion to SKILL.md)

Load this file for any job that touches `presentation/`, theme, or widgets. It is the **general method**. The app's identity (brand, palette, fonts, component look) lives in that app's `DESIGN_SYSTEM.md` at the Flutter project root (e.g. `mobile/DESIGN_SYSTEM.md`). If the file is missing, create it in the first UI job (see §11), and get the design direction approved before building screens on top of it.

Examples use `package:material_ui/material_ui.dart` (Material moved out of the framework; `package:flutter/material.dart` is deprecated from Flutter 3.47). `material_ui` does not re-export everything: `SemanticsService` needs `package:flutter/semantics.dart`, and `HapticFeedback` needs `package:flutter/services.dart`.

Provenance: the owner's UI/UX system (`docs/ui-ux-system.md`) is the source for the principles, the anti-generic rules (§1), the component list (§4), the package candidates (§10), the 6 screen questions (§8), the rubric (§9) and the design-system contents (§11). It was reconciled 2026-12-06. Material 3, the Apple HIG and package sources add the concrete numbers and Flutter specifics, and a compile probe on Flutter 3.50.2 backs the package choices.

---

## 1. Principles

1. **Tokens, not values.** Every color, text style, spacing, radius, elevation and duration comes from the theme. A literal in a widget is a defect.
2. **Every state is designed.** Loading, empty, error, partial and success each have a deliberate look. Loading means a skeleton (§5).
3. **One primary action per screen.** Hierarchy makes it obvious within one second.
4. **Feedback for every action**: pressed, in progress, success, failure, and a way to recover.
5. **Motion explains, never decorates.** It is short and consistent, never blocks input, and is reduced when the user asks (§7).
6. **Accessible by construction**: 48dp targets, semantics, 4.5:1 contrast, 200% text, dark mode.
7. **Verified with real pixels.** No visual claim without screenshots (see `visual-review.md`).

### Anti-generic design rules (owner's rules)
Every design decision must serve a purpose. Don't confuse minimalism with an empty or boring app.

**Strictly avoid:**
- excessive gradients
- random colors
- excessive rounded cards
- cards inside cards
- unnecessary borders
- excessive shadows
- random spacing
- inconsistent typography
- generic dashboard layouts
- excessive pill-shaped components
- unnecessary decorative icons
- excessive animations
- poorly aligned elements
- unnecessary text
- generic placeholder content
- visual clutter

**Prioritize:**
- strong visual hierarchy
- intentional whitespace
- professional typography
- consistent alignment
- purposeful use of color
- high-quality imagery
- clear information architecture
- a distinctive visual identity
- appropriate information density
- natural interactions
- polished micro-interactions

Don't copy another app; establish this app's own identity (DESIGN_SYSTEM.md).

**Project additions** (enforce the rules above in Flutter terms):
- [ ] No unthemed defaults: no raw `SnackBar`, no page-level spinner, no default underline fields, no default blue.
- [ ] Surfaces are layered with the M3 surface-container roles, not ad-hoc greys or extra borders and shadows.
- [ ] Empty and error states have an icon, one line of text and a next action. Copy is human, never developer text ("Error 500", "backend").
- [ ] The dark theme is designed and checked in a real screenshot, not just inverted.

---

## 2. Theme setup (one builder, both brightnesses)

```dart
import 'package:material_ui/material_ui.dart';

abstract final class AppTheme {
  static final light = _build(Brightness.light);
  static final dark = _build(Brightness.dark);

  static ThemeData _build(Brightness b) {
    final scheme = ColorScheme.fromSeed(seedColor: AppPalette.seed, brightness: b);
    final text = AppTypography.textTheme(scheme); // from DESIGN_SYSTEM.md fonts
    return ThemeData(
      colorScheme: scheme,
      textTheme: text,
      inputDecorationTheme: InputDecorationTheme(
        border: OutlineInputBorder(borderRadius: BorderRadius.circular(AppRadius.md)),
      ),
      pageTransitionsTheme: AppMotion.pageTransitions, // §7
      extensions: [StatusColors.of(b), AppMotion.standard],
    );
  }
}
```

- Widgets read `Theme.of(context).colorScheme`, `.textTheme` and `.extension<T>()!`. They never import a palette file directly.
- Static palette constants (an `AppPalette`/`app_colors.dart`) may exist only as **inputs** to the theme. This refines SKILL.md §14 "Design system": tokens are defined there and consumed through `ThemeData`.
- Colors `ColorScheme` lacks (success, warning, info, and their `on*`/container pairs) go in a `ThemeExtension` (`StatusColors`) with light and dark values and a real `lerp`.
- Text: use `TextTheme` roles (`displaySmall` … `labelSmall`). Need a variant? Use `copyWith(color: scheme.x)` from a role, never `TextStyle(fontSize: …)` from scratch.

## 3. Scales

| Token | Values | Notes |
|---|---|---|
| Spacing `AppSpacing` | 4, 8, 12, 16, 24, 32, 48 | 4dp base grid. Name by size (`xs…xxl`) or role (`gutter`, `section`). |
| Radius `AppRadius` | sm 8, md 12, lg 16, xl 28, full | Pick one radius per component type and record it in DESIGN_SYSTEM.md. |
| Elevation | 0, 1, 3, 6 (M3 levels 0–3) | M3 shows elevation by surface tint, so prefer surface-container roles to shadows. |
| Motion `AppMotion` | short 150ms, medium 250ms, long 400ms | Same values as M3 `Durations.short3`, `.medium1`, `.medium4`. See §7. |
| Curves | `Easing.standard` (in-place change), `Easing.emphasizedDecelerate` (enter), `Easing.standardAccelerate` (exit) | M3 easing tokens from `material_ui`. |
| Touch target | ≥ 48×48dp (Android), ≥ 44×44pt (iOS) | M3 "at least 48 x 48dp"; HIG iOS default control 44x44 pt. |
| Breakpoints | compact < 600, medium 600–840, expanded ≥ 840 | Adapt by available width (`LayoutBuilder`), never by device type. Text-heavy lists and forms keep a readable max width (about 640–720dp) on medium and expanded widths, centered; never stretch rows edge to edge on a tablet. |

## 4. Component library (shared widgets in one app-wide folder, e.g. `lib/widgets/`; record the location in DESIGN_SYSTEM.md)

Create or improve these where the app needs them. They follow the design system only, and none are built speculatively; avoid abstractions without a practical benefit.
- Buttons (`AppButton`): primary, secondary, tertiary/text, destructive, icon. Loading spinners live *inside* buttons, and the button keeps its width while loading.
- Text fields (+ email/password/name variants with keyboard type, autofill hints and input action) and search bars
- Navigation bars, app bars, bottom sheets
- Dialogs (`AppDialog`): confirm, destructive confirm (the verb names the action, e.g. "Delete", and is styled destructive; Cancel is the safe default), and an input dialog with inline validation (§4B)
- Cards (no cards inside cards), chips and filters, list items, section headers, image components (cached, with placeholder and error states)
- Skeleton loaders (§5), empty states, error states
- `AppToast` (§6), which replaces the default toasts and snackbars
- `StateView` / `AsyncStateSwitcher`: an AnimatedSwitcher over loading → content → empty → error (§7)
- Paginated list footer (§4A): loading, load-more error with inline retry, end of list

Record each component's look (radius, padding, variants) in DESIGN_SYSTEM.md.

### 4A. Lists with incremental pagination

- Load the next page before the end is reached (about one screen of rows left), never on a button.
- While a page loads, the footer shows one or two skeleton rows shaped like real rows, not a spinner.
- A failed page load keeps the rows already loaded. The footer shows a short message and a Retry button; no toast and no full-screen error.
- Never fire a second request while one is in flight. De-duplicate rows by id when pages shift under inserts or deletes.
- The end of the list shows nothing, or a quiet end marker. Don't leave a skeleton showing.
- Pull-to-refresh reloads page 0 and keeps the current rows visible until it succeeds.
- Each row has a semantics label that includes its primary text. Screen readers can reach the Retry button.

### 4B. Inline validation (forms and input dialogs)

- Validate on submit, then live as the user edits. Never show an error on an untouched field.
- Show the error under the field as its `errorText`, in specific words ("Title can't be empty", "Up to 100 characters"). Never put it in a toast.
- The submit action is enabled when the input could be valid. When the input is unchanged, a disabled Save is fine.
- Errors are announced to screen readers (`errorText` is announced; for custom fields, announce politely), keep focus in the field, and pass AA contrast in both themes.
- Mirror the server rules exactly (length counted the same way, trimming). A server rejection maps back to the field.

## 5. Loading = skeletons (rule)

- Every screen, list or section that **loads data** shows a skeleton shaped like the final layout, with the same rows, avatar sizes and text line counts.
- **Never** a centered page-level `CircularProgressIndicator`. Spinners are allowed only inside buttons and for short inline actions (a field-level check, a "load more" footer, pull-to-refresh).
- Refreshing content that's already shown keeps the content visible with a subtle indicator; it does not swap back to skeletons.
- Default: **skeletonizer** (3.0.0, verified 2026-12-06: 160/160 pub points; compiles and runs with Flutter 3.50.2 + material_ui 1.12.0 in a probe). Fallback: a small custom shimmer built from tokens (`surfaceContainerHighest` → `surfaceContainerLow` gradient) if the package ever breaks.
- skeletonizer 3.x gotchas:
  - `SkeletonizerConfigData` is **no longer a ThemeExtension**. Provide it with `SkeletonizerConfig` in `MaterialApp.builder`.
  - By default it follows the **platform** brightness, not the app theme. Always pass `brightness: Theme.of(context).brightness`.
  - `ShimmerEffect` is also exported by flutter_animate. Import flutter_animate with `hide ShimmerEffect` in files that use both.
  - The `effect:` argument is deprecated; use `effectResolver`.

```dart
// MaterialApp(builder: appSkeletonConfig, ...)
Widget appSkeletonConfig(BuildContext context, Widget? child) {
  final theme = Theme.of(context);
  final s = theme.colorScheme;
  final reduce = AppMotion.reduced(context);
  return SkeletonizerConfig(
    data: SkeletonizerConfigData(
      brightness: theme.brightness,
      effectResolver: (_) => reduce
          ? SolidColorEffect(color: s.surfaceContainerHighest)
          : ShimmerEffect(baseColor: s.surfaceContainerHighest, highlightColor: s.surfaceContainerLow),
    ),
    child: child!,
  );
}
// Screen: Skeletonizer(enabled: state.isLoading, child: ListView(... fake items shaped like real ones ...))
```
- Skeleton colors come only from the theme (light and dark). No hardcoded greys.
- Screen readers: while loading, expose one "Loading <thing>" label, not the fake text.

## 6. Feedback = `AppToast`, not default SnackBars (rule)

API (one place, used everywhere):
```dart
AppToast.success(context, 'Saved');
AppToast.error(context, "Couldn't save. Check your connection.",
    action: ToastAction('Retry', onRetry));
AppToast.info(context, message, {ToastAction? action, Duration? duration});
AppToast.warning(context, message, {ToastAction? action, Duration? duration});
```
Behavior contract:
- Top of screen, floating, below the status bar / safe area (`MediaQuery.paddingOf(context).top`), with horizontal margins.
- Icon + semantic color from the theme: `error`/`onError` from `ColorScheme`; success/warning/info from `StatusColors`. Respects dark mode. The surface treatment is the app's choice, recorded in DESIGN_SYSTEM.md (e.g. one neutral inverse-surface toast with status shown by icon color). Toast height doesn't change with or without an action.
- Optional single action. Swipe to dismiss. Auto-dismiss after 4s by default, 7s when there is an action.
- One toast visible at a time; a new toast replaces the current one (owner's choice, 2026-12-06; it was "at most 2").
- Announced to screen readers with `SemanticsService.sendAnnouncement(View.of(context), message, Directionality.of(context), assertiveness: …)`. `SemanticsService.announce` is deprecated in Flutter 3.50. Use `assertive` for errors and `polite` otherwise.
- Readable at 200% text: the text wraps, the toast grows, nothing overflows.
- Never use a toast for a critical error that needs a decision (data loss, payment, destructive confirm). Use a dialog; M3 ranks dialogs "High priority … block app usage until the user takes a dialog action".
- **No `ScaffoldMessenger.of(context).showSnackBar` in feature code.** Only the `AppToast` implementation may touch overlays/messengers.

Decision record (2026-12-06): **custom Overlay-based `AppToast`, no package.**
- toastification 3.2.2 (150/160 pub points, works on Flutter 3.50.2) was evaluated.
  - Against it: about 3.6k lines and 4 extra dependencies (uuid, equatable, collection, pausable_timer). It doesn't announce to screen readers, and it needs a wrapper anyway for theme colors and the 2-toast limit (its default `maxToastLimit` is 10).
- A custom `OverlayEntry` widget of about 170 lines met every point above. The probe tests (6/6 pass) covered:
  - top position below the safe area
  - auto-dismiss after 4s, and 7s with an action
  - the visible-toast limit, with the action callback (the probe used 2; the rule is now 1)
  - swipe dismiss
  - the screen-reader announcement on the accessibility channel
  - no overflow at 2× text
- Implementation notes:
  - Use `Overlay.of(context, rootOverlay: true)` and a static list of visible entries.
  - Position with `Positioned(top: safeTop + 8 + index * slot)` inside a `Dismissible(direction: up)` → `Material(color, elevation 3, radius md)`.
  - Lay out as Row(icon, Expanded(text), optional TextButton).
  - Animate in with `AppMotion` (fade + small slide), instant if reduced (§7).
  - Test with `setMockDecodedMessageHandler(SystemChannels.accessibility, …)` to assert the announcement.
- Deliberate deviations from M3 snackbar guidance, by the project owner: M3 puts snackbars "towards the bottom of the screen", says "Consecutive snackbars must appear one at a time", and keeps snackbars with actions on screen until dismissed. This system uses top placement, up to 2 toasts, and a longer auto-dismiss for action toasts. Reconsider these if users miss action toasts.

## 7. Motion (rule)

- **Tokens only**: `AppMotion` (ThemeExtension or `abstract final class`) with `short` 150ms, `medium` 250ms, `long` 400ms and the curves from §3. No `Duration(milliseconds: …)` or `Curves.x` literals in widgets.
- **One reduced-motion check**, used everywhere:
```dart
static bool reduced(BuildContext c) =>
    MediaQuery.disableAnimationsOf(c) || MediaQuery.reduceMotionOf(c);
```
  Android's "remove animations" sets `disableAnimations`; iOS Reduce Motion sets `reduceMotion` and **not** `disableAnimations` (per Flutter API docs). Neither the `animations` package nor `flutter_animate` checks these flags itself. When the helper returns true, use instant or fade-only transitions and skip entrance and stagger effects.
- **Page transitions**: set once with `pageTransitionsTheme` (or the router's page builder) using the `animations` package (3.0.0, flutter.dev publisher, depends on material_ui). Use `SharedAxisPageTransitionsBuilder` for hierarchical/forward navigation and `FadeThroughPageTransitionsBuilder` for switching unrelated destinations (tabs). Never per screen. With go_router, build pages via one shared `pageBuilder` helper.
- **Entrance/stagger**: `flutter_animate` (4.5.2). Keep it short (≤ medium), subtle (fade + ≤ 8–16dp slide), staggered ≤ 40ms per item, capped at the first visible items, and never blocking input.
  - Its last release was 2024-11, but it still compiles and runs on Flutter 3.50.2 (probe, 2026-12-06).
  - If it ever breaks, fall back to `TweenAnimationBuilder` / implicit animations with the same tokens.
- **State changes**: an `AnimatedSwitcher` (duration `AppMotion.medium`) between loading skeleton → content → empty → error, keyed by state type.
- **Press feedback**: Material ink or a scale ≥ 0.97 over `short`. Add **light haptics** on key actions only (submit, toggle, destructive confirm), via `HapticFeedback.selectionClick()` / `lightImpact()`, never on every tap.
- **No jank**: animate transforms and opacity, not layout. In lists, animate the item widget, not the whole list. Never call `setState` per frame on a parent of the list. Wrap heavy animated subtrees in `RepaintBoundary`. Apple HIG: "Add motion purposefully … Don't add motion for the sake of adding motion"; "Make motion optional."

## 8. Screen checklist: the 6 questions (owner's)

Every screen must answer these. The builder writes the answers in `factory/<job-id>/evidence/README.md` for each new or changed screen, and the reviewers check them:
1. What is the purpose of this screen?
2. What should the user notice first?
3. What is the primary action?
4. Is the information easy to understand?
5. Can the user complete their task with minimal friction?
6. What happens when something goes wrong?

Checked alongside (M3/HIG specifics):
- loading uses a skeleton (§5);
- empty and error states have a recovery action;
- touch targets ≥ 48dp;
- text contrast ≥ 4.5:1 (3:1 for large text);
- no overflow at 320dp, on tablet or at 200% text;
- reduced motion honored.

## 9. Scoring rubric (owner's; reviewer-ui, out of 100)

Score each **changed screen**, 10 points per area:

| Area | /10 | Look for (observable evidence) |
|---|---|---|
| Visual hierarchy | 10 | The focal point and primary action are obvious within one second |
| Typography | 10 | TextTheme roles only; a clear scale; readable line length and height |
| Color consistency | 10 | Scheme roles used with intent; no random colors; dark mode designed |
| Spacing and alignment | 10 | On the spacing scale with rhythm; consistent alignment and grid |
| Component quality | 10 | Shared components, consistent with DESIGN_SYSTEM.md; no unthemed defaults |
| Usability | 10 | The 6 questions answered well; minimal friction; good feedback; recovery from errors |
| Accessibility | 10 | ≥ 48dp targets; AA contrast (4.5:1 text, 3:1 large); semantics labels; announcements; reduced motion |
| Responsiveness | 10 | No overflow at 320dp, on tablet or at 200% text (tests + large-text screenshot) |
| Visual originality | 10 | A distinctive identity; none of the "strictly avoid" patterns (§1) |
| Overall polish | 10 | Micro-interactions, states and details feel finished in light and dark |

- Scores must be justified with observable evidence: a screenshot file, or `file:line`. Never inflate scores to declare completion.
- **Factory thresholds:** PASS needs ≥ 85 during development and ≥ 90 for release jobs. The owner's aim is ≥ 90, so a development PASS between 85 and 89 lists what would reach 90.
- **Any blocking finding forces CHANGES regardless of score:**
  - an AA contrast failure
  - overflow or clipped text
  - a missing designed state
  - a page-level spinner
  - a raw SnackBar
  - a hardcoded color, size or duration
  - no real screenshots for a changed screen

## 10. Packages policy

- **Approved** (verified on Flutter 3.50.2 + material_ui 1.12.0 on 2026-12-06): `skeletonizer` ^3.0.0, `animations` ^3.0.0, `flutter_animate` ^4.5.2. No toast package; `AppToast` is a custom widget.
- **Fonts:** bundle the typeface as an asset (check the license, e.g. OFL) and declare it in pubspec. With `google_fonts`, set `GoogleFonts.config.allowRuntimeFetching = false` and ship the files, so no font is fetched at runtime.
- **Candidates** (evaluate when a job needs them; not yet verified): `google_fonts`, `flutter_svg`, `cached_network_image`, `lucide_icons_flutter`, `shadcn_ui`. `shadcn_ui` brings its own design language and theming; adopt it only as a deliberate DESIGN_SYSTEM.md decision, not alongside Material by accident.
- Before adding any package, check four things:
  1. compatibility, maintenance status (publisher, points, last release) and existing dependencies;
  2. performance and app-size implications;
  3. a compile-and-test probe on the pinned Flutter version;
  4. a reason a native Flutter solution of equivalent quality isn't enough.

  Record the package in DESIGN_SYSTEM.md. Don't install unnecessary dependencies.
- Re-verify the approved list whenever Flutter is upgraded (knowledge/flutter-conventions.md: after a Flutter upgrade, rebuild).

## 11. Per-app `DESIGN_SYSTEM.md` (at the Flutter project root)

It holds the identity, not the method. It defines and documents:
- brand identity
- primary, secondary and semantic colors (`StatusColors`)
- background and surface colors
- light and dark themes
- typography scale, font families and weights
- spacing, radius and elevation/shadow scales
- iconography (one family)
- animation durations and curves (from §7)
- responsive breakpoints
- accessibility requirements
- component styling (a screenshot per §4 component once built)
- navigation patterns
- the approved packages actually used, with versions

Implement it with `ThemeData`, `ColorScheme`, `TextTheme`, `ThemeExtension` and tokens (§2), with no hardcoded styling.

**Design direction comes first.** The design-system job runs in this order:
1. Research references (Mobbin, Dribbble, Refero, Figma Community, the Apple HIG, Material 3). Analyze their hierarchy, type, color, spacing, navigation, components, density, interactions, accessibility and micro-interactions. If browsing is unavailable, ask the owner for references.
2. Propose a distinctive visual direction, never a copy.
3. Get the owner's approval before building on it.
4. Build the tokens and components.
5. Build one representative screen as a proof, with screenshots and review (visual-review.md §3A, §3B).
6. Roll it out in small, reviewable jobs.

Agents read DESIGN_SYSTEM.md before any UI work. Changing it is a design decision, so it goes through the factory and needs the owner's approval of the direction.

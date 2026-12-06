# Flutter UI/UX System (companion to SKILL.md)

Load this file for any job that touches `presentation/`, theme, or widgets. It is the **general method**. The app's identity (brand, palette, fonts, component look) lives in that app's `DESIGN_SYSTEM.md` at the Flutter project root (e.g. `mobile/DESIGN_SYSTEM.md`). If the file is missing, create it in the first UI job (see §11), and get the design direction approved before building screens on top of it.

Examples use `package:material_ui/material_ui.dart` (Material moved out of the framework; `package:flutter/material.dart` is deprecated from Flutter 3.47). `material_ui` does not re-export everything: `SemanticsService` needs `package:flutter/semantics.dart`, and `HapticFeedback` needs `package:flutter/services.dart`.

Provenance: drafted 2026-12-06 from Material Design 3, the Apple HIG, the package sources and a compile probe on Flutter 3.50.2. The anti-generic rules (§1), the 6 screen questions (§8) and the rubric (§9) were drafted by the assistant and are **pending human review**.

---

## 1. Principles

1. **Tokens, not values.** Every color, text style, spacing, radius, elevation and duration comes from the theme. A literal in a widget is a defect.
2. **Every state is designed.** Loading, empty, error, partial and success each have a deliberate look. Loading means a skeleton (§5).
3. **One primary action per screen.** Hierarchy makes it obvious within one second.
4. **Feedback for every action**: pressed, in progress, success, failure, and a way to recover.
5. **Motion explains, never decorates.** It is short and consistent, never blocks input, and is reduced when the user asks (§7).
6. **Accessible by construction**: 48dp targets, semantics, 4.5:1 contrast, 200% text, dark mode.
7. **Verified with real pixels.** No visual claim without screenshots (see `visual-review.md`).

### Anti-generic design rules
A screen fails review when it looks like an unstyled template. Check each:
- [ ] A clear focal point and a visible type hierarchy (at most 3 text sizes per screen), not a stack of same-weight text.
- [ ] Brand color used with intent: the primary action plus accents, not every surface.
- [ ] Surfaces are layered with the M3 surface-container roles, not white-on-white or grey boxes.
- [ ] Spacing follows the scale with rhythm (related items closer, groups further apart), not uniform 16dp everywhere.
- [ ] Shapes and radii are consistent per component type, from tokens.
- [ ] Icons come from one family, at consistent size and weight, each with a meaning.
- [ ] Empty and error states have an icon or illustration, a one-line explanation and a next action, never just "No data".
- [ ] Copy is specific and human ("Couldn't save your note"), never developer text ("Error 500", "backend").
- [ ] No default-looking widgets left unthemed: raw `SnackBar`, bare `CircularProgressIndicator` on a page, unstyled `TextField` underline, default blue.
- [ ] Dark theme designed, not inverted: check contrast and elevation tint in dark mode too.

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
| Breakpoints | compact < 600, medium 600–840, expanded ≥ 840 | Adapt by available width (`LayoutBuilder`), never by device type. |

## 4. Component library (shared widgets, `presentation/widgets/`)

Build these once per app, styled only from tokens, and record their look in DESIGN_SYSTEM.md:
- `AppButton` (primary / secondary / text / destructive, with loading state; the spinner lives *inside* the button)
- `AppTextField` (+ email/password/name variants: keyboard type, autofill hints, input action)
- `AppToast` (§6)
- Skeletons: `AppSkeleton` wrapper + per-list skeleton item builders (§5)
- `StateView` / `AsyncStateSwitcher`: an AnimatedSwitcher over loading → content → empty → error (§7)
- `EmptyState`, `ErrorState` (icon, title, one line, action)
- `AppDialog` (confirm / destructive confirm), `AppBottomSheet`
- `SectionHeader`, `AppListTile`, `AppCard`, `AppAvatar` (only what the app actually needs; no speculative components)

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
- Icon + semantic color from the theme: `error`/`onError` from `ColorScheme`; success/warning/info from `StatusColors`. Respects dark mode.
- Optional single action. Swipe to dismiss. Auto-dismiss after 4s by default, 7s when there is an action.
- At most 2 visible; a new toast removes the oldest.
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
  - at most 2 visible, with the action callback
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

## 8. Screen checklist: the 6 questions

The builder answers these in `factory/<job-id>/evidence/README.md` for every new or changed screen, and the reviewers check them:
1. **Job:** what is the one thing the user comes here to do, and what is the primary action?
2. **States:** what does each state look like (loading skeleton, empty, error with recovery, partial, success), and how do they transition?
3. **Hierarchy:** what is seen first, second and third, and does the layout make that obvious within one second?
4. **Feedback:** for every action, what is shown on press, while in progress, on success and on failure? Can the user undo or retry?
5. **Adaptivity:** does it hold at 320dp wide, on a tablet, in landscape, at 200% text and in dark mode, without overflow or clipped text?
6. **Accessibility:** 48dp targets, semantic labels on icons and images, logical focus/reading order, 4.5:1 text contrast (3:1 large text), reduced motion honored?

## 9. Scoring rubric (reviewer-ui, out of 100)

| Area | Points | Full marks when |
|---|---|---|
| Hierarchy & layout | 15 | Clear focal point and primary action; spacing rhythm on the scale; aligned grid |
| Tokens & consistency | 15 | No literals; shared components reused; radii and icons consistent with DESIGN_SYSTEM.md |
| Typography | 10 | TextTheme roles only; ≤ 3 sizes per screen; readable line length and height |
| Color & contrast (light + dark) | 15 | Scheme roles used with intent; AA contrast in both themes; dark mode designed |
| States | 15 | Skeleton loading, empty, error with recovery and success all present and styled |
| Feedback & motion | 10 | AppToast and dialogs used correctly; motion tokens; reduced motion honored; press feedback |
| Responsiveness & text scale | 10 | No overflow at 320dp, tablet or 200% text (widget tests + large-text screenshot) |
| Accessibility | 10 | 48dp targets, semantics labels, focus order, announcements |

- **PASS** needs ≥ 85 during development and ≥ 90 for release jobs.
- **Any blocking finding forces CHANGES regardless of score**: AA contrast failure, overflow or clipped text, a missing designed state, a page-level spinner, raw SnackBar, hardcoded color/size/duration, or no real screenshots for changed screens.
- Show the per-area score with evidence (screenshot file or file:line) for each deduction.

## 10. Packages policy

- Approved UI packages (verified on Flutter 3.50.2 + material_ui 1.12.0 on 2026-12-06): `skeletonizer` ^3.0.0, `animations` ^3.0.0, `flutter_animate` ^4.5.2. No toast package (custom `AppToast`).
- Adding any other UI package needs four things:
  1. a pub.dev check: publisher, points, last release date and SDK constraints;
  2. a compile-and-test probe on the pinned Flutter version;
  3. a reason a ~200-line widget can't do the job;
  4. a line in DESIGN_SYSTEM.md.
- Prefer packages published by `flutter.dev` or verified publishers. Avoid any package that hardcodes `package:flutter/material.dart` colors you can't theme.
- Re-verify the approved list whenever Flutter is upgraded (knowledge/flutter-conventions.md: after a Flutter upgrade, rebuild).

## 11. Per-app `DESIGN_SYSTEM.md` (at the Flutter project root)

It holds the identity, not the method:
- Brand: personality in 3 words and a do/don't mood list.
- Palette: seed and brand colors, `StatusColors` values for light and dark, and contrast checks.
- Typography: font families, licensing, the TextTheme role mapping.
- Tokens: the concrete spacing, radius and elevation choices for this app (subset or extension of §3).
- Components: the look of each §4 component (radius, padding, variants) with a screenshot per component once built.
- Motion: any app-specific transitions (still from §7 tokens).
- Approved packages actually used, with versions.

Agents read it before any UI work. Changing it is a design decision, so it goes through the factory and needs human approval of the direction.

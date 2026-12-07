# Voxa design system

Status: **approved** by the owner on 2026-12-06 (job 003), with the decisions below. Changing this file is a design decision: it goes through the factory and needs the owner's approval.

**Owner's decisions (2026-12-06).**
- Accent: ultramarine. Serif: titles and the empty state only.
- Home empty state: a filled (primary) "New chat" button, and the FAB is hidden while the list is empty, so there is never a duplicate action.
- List end: the quiet "No more conversations" marker. No illustration: the waveform icon stays.
- Toasts: one neutral "ink" toast on the inverse surface (§7). Status shows by icon color only, errors get a subtly tinted surface, the height is the same with or without an action, and only one toast is visible at a time.
Method: `.claude/skills/flutter/ui-system.md`. Research: `factory/003-voxa-conversations/design/references.md`. Specimen: `lib/dev/main_specimen.dart` (development only).

## 1. Identity: "spoken ink"
Voxa turns what you say into words you can come back to. The interface reads like a well-set page of a transcript. It uses warm paper, near-black ink, and one ultramarine accent that marks the thing you can act on.
- **Typography carries the personality.** A narrow editorial serif speaks: screen titles, dialog titles and empty-state lines. A clean grotesk does the work: rows, labels, buttons and body text.
- **One accent, used with purpose.** Ultramarine marks only the primary action, focus, selection and links. Secondary actions are neutral and tonal.
- **Tone, not decoration.** There are no cards per row, no gradients and no decorative icons. Borders appear only on input fields. A shadow appears only on surfaces that float above content (toasts, menus, the FAB). Rows are separated by spacing.
- **Calm states.** Loading uses skeletons. An empty or error state is one icon, one serif line and one next step. Copy is human: sentence case, no exclamation marks, no "we".

## 2. Color (`core/theme/app_palette.dart`, `status_colors.dart`, `toast_colors.dart`)
Widgets read `Theme.of(context).colorScheme`, `StatusColors.of(context)` and `ToastColors.of(context)`. The palette file is input to the theme only. AA contrast for every text pair, plus 3:1 for icons and field borders, is asserted in `test/core/theme/app_palette_contrast_test.dart`.

| Role | Light | Dark | Use |
|---|---|---|---|
| surface (paper) | `#F8F6F1` | `#141311` | page background |
| surfaceContainerLow / / High / Highest | `#F3F0EA` `#EEEAE3` `#E9E5DD` `#E3DED5` | `#1C1A17` `#211F1C` `#2B2925` `#36332F` | layered surfaces (dialogs use High), skeleton bones (Highest) |
| onSurface (ink) | `#1B1A17` | `#ECE8E1` | text |
| onSurfaceVariant | `#59554E` | `#B7B1A7` | secondary text, dates, section headers |
| outline / outlineVariant | `#7B766F` / `#D5D0C6` | `#8C867D` / `#403D38` | field borders / dividers (rare) |
| primary / onPrimary | `#2B35C8` / `#FFFFFF` | `#B4B9FF` / `#151A63` | the accent: primary button, FAB, focus, text buttons |
| primaryContainer | `#E1E2FB` | `#2C34A6` | selection, text selection |
| secondary(Container) | neutral `#E7E3DB` | neutral `#3A3732` | tonal secondary buttons |
| error / errorContainer | `#B3261E` / `#F9DEDA` | `#FFB4AB` / `#93000A` | destructive actions, field errors |

`StatusColors` has four tones: success, info, warning, and danger (danger equals the error roles). Each tone has a `color` (icon), an `onColor`, a `container` and an `onContainer` (status surfaces such as a form error banner). Light: success `#1D6B3A`/`#D9EEDD`, info `#245B78`/`#D8E8F1`, warning `#8A5200`/`#F8E6C8`. Dark: success `#8DD3A1`/`#17432A`, info `#9DC9E4`/`#173E57`, warning `#F0BE6E`/`#4F3505`. The dark theme is designed separately: graphite instead of inverted paper, a lighter periwinkle accent with dark text on it, and lower-chroma containers.

`ToastColors` (the ink toast): surface = `inverseSurface` (light theme `#2F2D29`, dark theme `#ECE8E1`), text = `onInverseSurface`, action = `inversePrimary` (`#B8BCFF` / `#2B35C8`), error surface `#3D2A27` / `#F2DDD8`. The icon colors are the opposite theme's status colors, which are designed for that surface (light theme: `#8DD3A1` `#9DC9E4` `#F0BE6E` `#FFB4AB`; dark theme: `#1D6B3A` `#245B78` `#8A5200` `#B3261E`). Text and action ≥ 4.5:1 and icons ≥ 3:1 on both toast surfaces, in both themes (contrast test).

## 3. Typography (`core/theme/app_typography.dart`)
| Role | Family | Size/line | Weight | Typical use |
|---|---|---|---|---|
| displayLarge / Medium / Small | Instrument Serif | 56/60, 44/48, 36/40 | 400 | brand moments (splash "Voxa") |
| headlineLarge / Medium / Small | Instrument Serif | 32/38, 28/34, 24/30 | 400 | screen titles (app bar = headlineSmall), dialog titles, empty/error lines |
| titleLarge / Medium / Small | Instrument Sans | 20/28, 16/24, 14/20 | 600 | row titles (titleMedium), section titles |
| bodyLarge / Medium / Small | Instrument Sans | 16/24, 14/20, 12/16 | 400 | body, dialog messages, toast text |
| labelLarge / Medium / Small | Instrument Sans | 14/20, 12/16, 11/16 | 600/500/500 | buttons, dates, section headers |

- Bundled assets: Instrument Sans Regular, Medium and SemiBold; Instrument Serif Regular and Italic. Both families are by Rodrigo Fuenzalida and Jordan Egstad, © 2022 The Instrument Sans/Serif Project Authors, under the **SIL Open Font License 1.1** with no Reserved Font Name. The licence texts are in `assets/fonts/OFL-*.txt` and are registered with `LicenseRegistry` (`core/theme/font_licenses.dart`). The fonts are never fetched at runtime and `google_fonts` is not used. Size: about 400 KB.
- Rules: use `TextTheme` roles only. A variant is a `copyWith(color: …)` of a role. No light weights. Serif is never used below 24 or for body text.

## 4. Space, shape, elevation, layout (`app_spacing.dart`, `app_radius.dart`, `app_elevation.dart`, `app_sizes.dart`)
- Spacing (4dp grid): xs 4, sm 8, md 12, lg 16, xl 24, xxl 32, xxxl 48. The screen inset is lg (16) on lists and xl (24) on forms.
- Radius: sm 8 (tooltips, swatches), **md 12** (buttons, fields, toasts, menus), **lg 16** (dialogs, FAB), xl 28 (sheets). Rows have no radius.
- Elevation: level0 0, level1 1 (FAB), level2 3 (toasts, menus), level3 6. Dialogs use elevation 0 on `surfaceContainerHigh` over a 32% scrim. The theme sets no surface tint.
- Component tokens: touch target ≥ 48, button height 48, row minimum height 56, content max width 680, form max width 480, dialog width 280..420, toast max width 480, toast minimum height 56 (the same with or without an action), 1 toast at a time, 2 footer skeleton rows. Composer action 56 (mic or Send, one shared slot), mic ring 68, live transcript up to 4 lines and then it scrolls, voice panel at most 30% of the screen height. Spinner 20 with a 2.5 stroke and a 30% track ring.
- Breakpoints (`WidthClass`): compact < 600, medium 600..839, expanded ≥ 840. Lists and text center at 680 max on medium and expanded and never stretch edge to edge.

## 5. Iconography
Material Icons, **Outlined** style (`Icons.*_outlined` or the outline glyph), 24dp (20dp in buttons), one family only. Icons label actions and states and are never decorative. The empty state uses `graphic_eq_outlined` (a voice waveform, the brand-fit mark until there is an illustration).

## 6. Motion (`core/theme/app_motion.dart`)
- `AppMotion` ThemeExtension: short 150, medium 250, long 400 ms (M3 short3/medium1/medium4). Curves: `standard` = `Easing.standard`, `enter` = `Easing.emphasizedDecelerate`, `exit` = `Easing.standardAccelerate`. It also holds the loading delay (200 ms), the skeleton shimmer cycle (1600 ms) and the toast dwell time (4 s, or 7 s with an action).
- `AppMotion.reduced(context)` returns true for Android "Remove animations" (`disableAnimations`) or iOS Reduce Motion (`reduceMotion`). When it is true, durations resolve to zero, skeletons become a solid tone, toasts appear instantly and page transitions become a plain fade.
- Pages use one shared-axis horizontal transition, set once in `pageTransitionsTheme`. State changes use one `AnimatedSwitcher` fade (medium). There are no staggered entrances. Haptics fire only on destructive confirm.

## 7. Components (`lib/widgets/`: every widget reused across screens lives here)
| Component | Look and behavior | Specimen shot |
|---|---|---|
| `AppButton` primary / secondary / tertiary / destructive, `AppIconButton` | md radius, 48 high, labelLarge. Primary is ultramarine filled, secondary is neutral tonal, tertiary is text, destructive is error filled. Loading shows a spinner (full faint track ring plus the moving arc) inside, keeps width and colors, ignores taps, and reads "In progress". | `b-specimen-buttons-*` |
| `AppToast` (+ `ToastCard`) | The ink toast: top of screen below the safe area, 16 side margins, `inverseSurface` card (error: tinted surface), status icon in its status color, `onInverseSurface` text, optional `inversePrimary` text action, md radius, level2, min height 56 for every variant. Swipe up to dismiss. 4 s / 7 s. One at a time: a new toast replaces the current one. From 1.3× text, an action sits under the message instead of beside it. Announced (assertive for errors). | `b-specimen-feedback-*`, `b-specimen-toast-live-*` |
| `AppDialog.confirm / destructive / input` | `surfaceContainerHigh`, lg radius, serif title, one message, "Cancel" (text, leading) and a specific verb (trailing). The leading action can be renamed with `dismissLabel` (e.g. "Not now" on a permission rationale). Input: prefilled and selected, inline `errorText` with an error icon. It validates on submit and then live, announces errors and keeps focus. Server errors map to the field. | `a-specimen-dialogs-*`, `a-specimen-dialog-live-*` |
| `AppListRow`, `AppSectionHeader` | One-line titleMedium title, muted labelMedium meta on the trailing side, optional 48dp "More options". 56dp tall, no divider. At ≥ 1.3× text the meta stacks under a 2-line title. Custom semantics actions. Headers are labelLarge, muted, sentence case. | `a-specimen-lists-*` |
| `AppSkeleton`, `AppListRowSkeleton`, `appSkeletonConfig` | skeletonizer that follows the theme brightness. Shimmer between `surfaceContainerHighest` and `Low`. Same anatomy as `AppListRow`. One "Loading …" label for screen readers. | `a-specimen-lists-*` |
| `StateView.empty / .error`, `AsyncStateSwitcher`, `DelayedReveal` | Icon 40, serif headlineSmall line, optional muted line, one action: tonal by default, filled (primary) when it is the screen's only action, as on the Home empty state. Error uses the error-colored icon, Retry and a live region. The switcher shows nothing for 200 ms, then the skeleton, and keeps data on screen during a refresh. | `a-specimen-states-*` |
| `PaginatedListFooter` | loading = 2 skeleton rows; error = muted line + Retry (text button), live region; end = nothing or a quiet centered label. | `a-specimen-lists-*`, `a-specimen-states-*` |
| `MicButton` (composer action slot), `VoiceStatusPanel` | 56dp filled primary circle in the composer's action slot, shared with Send: the mic shows while the field is empty, Send once there is text. States: mic (idle); spinner (starting, finishing); stop inside a `primaryContainer` ring that pulses to 68dp over the skeleton cycle (static at 68dp with reduced motion); greyed mic while a reply is pending; tonal mic-off when voice is unavailable. The voice panel sits above the composer on `surfaceContainer`: a "Listening" label (labelLarge, primary) over the live transcript (bodyLarge, 4 lines then scrolls), or "Reading the reply aloud" with Stop. Every state has an icon and text, and changes are announced. | job 005 `v1-assistant-listening-*`, `v1-assistant-speaking-*` |
| Existing: `AppTextField`, `PasswordField`, `SubmitButton`, `AuthFormLayout`, `AuthHeader`, `FormErrorBanner` | They take the new tokens automatically. `SubmitButton` should move onto `AppButton` in a later job. | n/a |

## 8. Navigation patterns
The project uses go_router routes from `AppRoutes` only. Home is a single list with one extended FAB "New chat" that shrinks on scroll (hidden while the list is empty, where the empty state's filled "New chat" is the one action), and account actions sit in the app bar's account menu. Row actions are reachable by touch-and-hold, the visible "More options" button and semantics actions. Swipe is only a shortcut that opens the delete confirmation. The specimen is not a route: it is a separate development entry point that `lib/main.dart` never imports, and a test enforces that.

## 9. Accessibility requirements
Touch targets ≥ 48dp. AA contrast in both themes, enforced by a test. Text works at 200% without overflow: there are widget tests at 320 and 1280 dp, text 1.0 and 2.0, light and dark. Semantics labels are present and announcements are polite for success and assertive for errors. Reduced motion is honored. There is no color-only meaning: every status has an icon and text.

## 10. Packages
| Package | Version | Why (ui-system.md §10 checks) |
|---|---|---|
| `skeletonizer` | ^3.0.0 (3.0.0) | Skeletons shaped like real rows. It is on the approved list and verified on Flutter 3.50.2 with 160/160 pub points. It depends only on the Flutter SDK, so it adds no transitive packages (see the pubspec.lock diff). Writing it natively would mean a custom shader-mask widget. |
| `animations` | ^3.0.0 (3.0.0) | The shared-axis page transition (flutter.dev publisher, approved). It depends only on Flutter and `material_ui`, both already present. |
| `flutter_animate` | not installed | No motion needs it; implicit animations cover everything. |
| `google_fonts` | not installed | Fonts are plain pubspec assets. |
| `speech_to_text` | ^7.5.0 | Voice input (job 005). Uses the platform recognizer, on-device where Android supports it. Bluetooth is off (`androidNoBluetooth`). |
| `flutter_tts` | ^4.2.5 | Reads replies aloud (job 005). iOS supports CocoaPods only; check on the first iOS build. |
| `permission_handler` | ^13.1.1 | Microphone permission flow (rationale, request, open settings). Needs compileSdk 37. Re-check the version before release. |
| `shared_preferences` | ^2.5.6 | Stores only the read-aloud on/off setting (flutter.dev). |
| Toast package | none | `AppToast` is custom (ui-system.md §6 decision). |

# Evidence: job 003, Phase A (design specimen)

**Capture method:** adb `screencap` (visual-review.md §2 A) on the Android emulator "Pixel 10 Pro Fold" (API 36, x86_64). The inner display was set to 1080×2400 px at 420 dpi, which is 411 dp wide (compact), with `wm size` and `wm density`. The app is the debug build of `lib/dev/main_specimen.dart` and uses the real bundled fonts. Variants: **light** = system light; **dark** = `cmd uimode night yes`; **text200** = `settings put system font_scale 2.0`. Android 14+ applies its non-linear scaling to large text, so display sizes grow less than body text. Each setting was reverted afterwards: night mode is `no`, font scale is 1.0, and the display override is reset. Taps on "Next section" and the live triggers went through the accessibility tree (uiautomator), not fixed coordinates.

Each variant (`light`, `dark`, `text200`) has these shots, named `a-specimen-<section>-<variant>.png`:

| Section | What it shows |
|---|---|
| `type` | The type scale: Instrument Serif display and headline roles, Instrument Sans title, body and label roles. |
| `color` | Surface layers, ink, the accent and the neutral secondary, with hex values. |
| `color-status` | The page scrolled to the bottom: `StatusColors` success, info, warning and danger (container, text, icon), plus error. |
| `space` | The spacing scale, radius tiles, elevation tiles (tone first) and the motion tokens line. |
| `buttons` | Primary, secondary, tertiary, destructive and icon buttons in enabled, disabled and loading states, plus the extended and collapsed FAB. |
| `dialogs` | Destructive confirmation and the input dialog (valid), shown in place. |
| `dialogs-input` | The input dialog in its error state ("Title can't be empty", error icon) and the confirmation dialog. |
| `dialog-live` | The real `AppDialog.destructive` over the 32% scrim. The inline specimen dialogs behind it are part of the specimen page, not part of the dialog. |
| `feedback` | The four toast kinds in place, the error one with a Retry action. |
| `toast-live` | Two real `AppToast`s (success, then error with Retry) at the top below the status bar, at most two, stacked. |
| `lists` | Section headers, typography-led rows with a muted date and "More options", a long title truncated, skeleton rows, and the footer skeleton. |
| `states` | Footer load-more error with Retry, the quiet end marker, the empty state (waveform icon, serif line, "New chat") and the error state (Retry). |

Spinners are animated, so a frame may catch only a short arc (e.g. `buttons-dark`). The emulator clock in the status bar is real.

Overflow at 320 dp and 1280 dp, text 1.0 and 2.0, light and dark, is covered by widget tests (visual-review.md §4), not by screenshots.

## Self-check (visual-review.md §3)
Fixed before the final shots, each confirmed in a new image:
1. The destructive button went grey while loading. The loading colors now win: `lib/widgets/app_button.dart`.
2. Rows on the specimen were indented twice. The lists page is now full-bleed, so the rows keep their own 16 dp inset.
3. Rows with "More options" were 72 dp tall. The padding is now trimmed so they are 56 dp, the same as rows without it.
4. Skeleton rows didn't reserve the trailing button, so their dates didn't line up with real rows. A 48 dp space is now reserved.
5. The dialog scrim (black 54%) muddied the warm paper. It now uses the M3 32% scrim from the theme.
6. At text200 the swatch names broke mid-word ("surfaceContainerLo / w"). The hex now wraps under the name.
7. The light outline was 2.92:1 on `surfaceContainerHighest`. It is now `#7B766F`, which reaches ≥ 3:1 (contrast test).

## The 6 screen questions: the design specimen (development only)
1. **Purpose:** to show the owner the proposed visual language (type, color, space, motion and every shared component in every state) before any feature screen is built on it.
2. **Noticed first:** the serif section title, then the specimen content. On the Type page that is the large serif "Voxa".
3. **Primary action:** "Next section" (the chevron), to move through the seven sections. Swiping does the same.
4. **Easy to understand:** each group has a muted label that says what it shows and how the token is meant to be used ("Primary: the one main action").
5. **Minimal friction:** one swipe or tap per section. The live dialog and toast triggers sit next to the in-place versions.
6. **When something goes wrong:** the specimen has no data, but it shows every failure pattern the app will use: the input error, the error toast with Retry, the load-more error with Retry, and the full error state with Retry.

**Unchanged screens that inherit the tokens:** Login, Register and Splash have no code or layout change, but they now pick up the warm paper background, the serif "Voxa" wordmark (displayMedium), ultramarine filled buttons with a 12 dp radius at 48 dp height instead of M3 pills, warm-grey field outlines and the shared-axis page transition. They were not captured in Phase A because Splash needs the backend. Phase B shots will include them.

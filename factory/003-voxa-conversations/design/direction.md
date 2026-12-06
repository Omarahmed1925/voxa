# Design direction: "spoken ink" (job 003, Phase A; waiting for owner approval)

**The direction.** Voxa turns speech into words you come back to, so the app reads like a calm, well-set transcript page. It uses warm paper surfaces, near-black ink, and **one ultramarine accent** that marks only what you can act on (the primary action, focus, selection). A narrow editorial **serif speaks**: screen titles, dialog titles, the empty-state line. A clean **grotesk works**: rows, labels, buttons. Surfaces are separated by tone and spacing. There are no cards per row, gradients or decorative icons. Borders appear only on input fields, and shadows only on toasts, menus and the FAB. Dark mode is designed on its own terms: warm graphite and a periwinkle accent, not an inversion of the light theme. Full spec: `mobile/DESIGN_SYSTEM.md`.

**Typeface and licence.** Instrument Serif (display and headline roles) and Instrument Sans 400/500/600 (everything else), both by Rodrigo Fuenzalida and Jordan Egstad. Licence: **SIL OFL 1.1**, © 2022 The Instrument Serif/Sans Project Authors, no Reserved Font Name. The files come from google/fonts and Instrument/instrument-sans. They are bundled in `mobile/assets/fonts/` with their licence texts, registered with `LicenseRegistry`, never fetched at runtime, and add about 400 KB.

**Palette rationale.** Paper `#F8F6F1` and ink `#1B1A17` give the page warmth without a tint wash. Ultramarine `#2B35C8` (dark `#B4B9FF`) is the single accent. It avoids the default Material violet the app used before and the signature hues of other assistants (terracotta, teal, green, gradients). The secondary role is neutral on purpose, so the accent keeps its meaning. `StatusColors` (success, info, warning, danger) appear only in toasts and states, always with an icon. Every text pair meets AA (4.5:1) and every icon and border meets 3:1 in both themes. A unit test asserts this.

**Patterns from `references.md`.** These are interaction patterns only, never another app's look:
- Typography-led rows (§Rec 1).
- Quiet sentence-case recency headers (§Rec 2).
- One "New chat" extended FAB (§Rec 3).
- A visible "More options" menu plus semantics actions, with swipe as a shortcut that opens the confirmation (§Rec 4).
- A rename dialog with inline `errorText` and an error icon (§Rec 5).
- "Delete conversation?" with "Cancel" and a destructive "Delete" (§Rec 6).
- Skeletons after 200 ms (§Rec 7).
- A footer with a skeleton, an inline Retry and a quiet end marker (§Rec 8).
- An empty state with one serif line and one step (§Rec 9).
- Live-region announcements (§Rec 11).
- Stacking the date under the title at large text (§Rec 12).

Generic UI is avoided by keeping all personality in the type pairing and spending boldness in one place, the serif. The rest stays quiet: no identical rounded cards, no all-caps eyebrows, no middle-dot meta strings, no staggered entrances (references.md §4).

**Open choices for the owner.**
1. Accent hue: ultramarine as proposed, or a warmer alternative such as deep teal-ink or oxblood. Only `AppPalette` changes.
2. Serif scope: titles and empty states only (proposed), or also the app-bar wordmark on Home.
3. Empty-state "New chat": a tonal button next to the FAB (proposed), or a filled button with the FAB hidden while the list is empty.
4. List end: a quiet "No more conversations" marker, or nothing.
5. A brand illustration for the empty state, in place of the waveform icon (`graphic_eq_outlined`).
6. Dark error and warning toasts use strong containers (`#93000A`, `#4F3505`). Keep them, or soften them.

**What changed besides new files.** At the owner's request, shared widgets moved to `mobile/lib/widgets/`: the six auth widgets moved too, and Login and Register changed imports only. Login, Register and Splash have no layout change, but they now show paper, the serif "Voxa", 12 dp ultramarine buttons and shared-axis transitions.

**Tests (all pass).**
- `flutter analyze`: no issues.
- `dart format --set-exit-if-changed lib test`: 0 changed.
- `flutter test`: **266 passed** (122 before).
- New coverage: contrast, theme tokens, reduced motion, AppButton, AppToast, AppDialog (§4B), StateView/AsyncStateSwitcher, list row, footer, specimen, and the release-isolation of `lib/dev` (with a recorded negative control). Overflow is tested at 320 and 1280 dp × text 1.0 and 2.0 × light and dark.

**Screenshots** (`../evidence/`, adb on the emulator at 411 dp; list and notes in `evidence/README.md`). The 12 sections, each in `light`, `dark` and `text200` (36 files, named `a-specimen-<section>-<variant>.png`): type, color, color-status, space, buttons, dialogs, dialogs-input, dialog-live, feedback, toast-live, lists, states.

Phase A stops here. Home, the conversation data layer and the backend wait for approval.

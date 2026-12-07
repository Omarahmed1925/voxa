# Evidence: job 003, Phase A (design specimen)

> Phase B (Home, Login, Register, Splash, and the specimen re-shoots) is listed in the second half of this file: **Phase B evidence (v1)**.

**Capture method:** adb `screencap` (visual-review.md §2 A) on the Android emulator "Pixel 10 Pro Fold" (API 36, x86_64). The inner display was set to 1080×2400 px at 420 dpi, which is 411 dp wide (compact), with `wm size` and `wm density`. The app is the debug build of `lib/dev/main_specimen.dart` and uses the real bundled fonts. Variants: **light** = system light; **dark** = `cmd uimode night yes`; **text200** = `settings put system font_scale 2.0`. Android 14+ applies its non-linear scaling to large text, so display sizes grow less than body text. Each setting was reverted afterwards: night mode is `no`, font scale is 1.0, and the display override is reset. Taps on "Next section" and the live triggers went through the accessibility tree (uiautomator), not fixed coordinates.

Each variant (`light`, `dark`, `text200`) has these shots, named `a-specimen-<section>-<variant>.jpg`:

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

---

# Phase B evidence (v1)

**Capture method:** adb `screencap -d <inner display>` on the same emulator (Pixel 10 Pro Fold, unfolded with `cmd device_state state 2`). Compact shots use 1080×2400 px at 420 dpi (411 dp wide); the expanded shots use the inner display's own 2076×2152 px at 390 dpi (about 850 dp wide). Variants work as in Phase A: light, dark (`cmd uimode night yes`) and text200 (`font_scale 2.0`). Everything was reset afterwards: night mode `no`, font scale 1.0, `wm size`/`density` reset, device state reset, and `show_ime_with_hard_keyboard` back to 0.

**App and backend:** a debug build of `lib/main.dart`, with real fonts, against the real `docker compose up -d --build` stack (backend + Postgres 16). The account and its 25 conversations were created through the API, and `updated_at` was set back with psql so that the Today, Yesterday, Previous 7 days and Earlier sections all appear. Loading and failure states need the network to stall or drop at the right moment, so these builds point at `API_BASE_URL=http://10.0.2.2:8091`. That is a local pass-through proxy (`capture-fault-proxy.py`) that forwards every request to `:8080` unchanged, except that on request it can hold or drop a chosen request: the health check (Splash), the first list page (skeleton, error) or later pages (footer loading and error). A dropped request is a closed connection, which is what the app sees when it goes offline. The proxy was stopped afterwards. The curl and database transcript is in `e2e-curl.txt`.

Spinners and shimmer are animated, so any frame may catch them mid-cycle. The status-bar clock is real.

## Screenshots: `v1-<screen>-<state>-<variant>.jpg`
| File(s) | Note |
|---|---|
| `v1-splash-connecting-{light,dark}` | Serif "Voxa", a spinner and "Connecting…" while the health check is held. |
| `v1-splash-error-{light,dark}` | The connection was dropped: cloud-off icon, "Couldn't connect to Voxa", the app's network message, and Retry. |
| `v1-login-default-{light,dark}` | Login, unchanged since stage 2; it only picks up the theme tokens (see the Phase A note above). |
| `v1-register-default-{light,dark}` | Register, also unchanged apart from the tokens; shows the password helper text. |
| `v1-home-skeleton-{light,dark,text200}` | The first page is held: 8 skeleton rows with the final anatomy (title bar, date bar), and no FAB. |
| `v1-home-empty-{light,dark,text200}` | A new account: waveform icon, serif title, one line of text, a filled "New chat", and no FAB (owner's decision). |
| `v1-home-error-{light,dark,text200}` | The first page was dropped: "Unable to load conversations", "Check your connection and try again.", and a tonal Retry. |
| `v1-home-loaded-{light,dark,text200}` | 25 real rows with recency headers, the muted time or date, "More options", and the extended FAB at the top. At text200 the meta wraps under the title. |
| `v1-home-footer-loading-{…}` | Scrolled to the end of page 1 while page 2 is held: 2 skeleton footer rows; the FAB has shrunk to its icon. |
| `v1-home-footer-error-{…}` | Page 2 was dropped: the inline "Couldn't load more conversations" with Retry; the rows are kept and there is no toast. At text200 the Retry button wraps below the text. |
| `v1-home-footer-end-{…}` | All 25 loaded: the quiet "No more conversations" marker, and the long title truncated with an ellipsis. |
| `v1-home-fab-reextended-light` | After a deliberate drag back up, the FAB shows "New chat" again. |
| `v1-home-row-menu-{…}` | The row menu: Rename, and Delete in the danger color. |
| `v1-home-rename-error-{…}` | The rename dialog after submitting an empty title: inline "Title can't be empty", the error icon, and the field keeps focus. |
| `v1-home-delete-confirm-{…}` | "Delete conversation?", the permanence line, Cancel, and a destructive Delete. |
| `v1-home-toast-{light,dark,text200}` | A row was tapped: the info ink toast "Chat arrives soon" (the temporary behavior until stage 4). |
| `v1-home-toast-renamed-light` | A real rename: the success ink toast, with the renamed row moved to the top as "Today". |
| `v1-home-loaded-expanded-{light,dark}`, `v1-home-footer-end-expanded-light` | Expanded width: rows centered at 680 dp, the bar title and the account button aligned with the column, and the FAB in the window corner. |

`b-specimen-<section>-<variant>.jpg` are the Phase B re-shoots of the specimen sections touched by the owner's decisions and the specimen-1 defects: color, space, buttons, feedback, toast-live, toast-replaced and states.

## Self-check fixes (visual-review.md §3), each confirmed in a new image
1. **The FAB came back extended after fast flings at the end of the list** (seen in the first footer shots). A finger lift reports a few pixels of upward drag, and with the list clamped at its end nothing reset the count. The FAB now follows only the user's own drags (`ScrollUpdateNotification.dragDetails`) and needs one upward drag of at least `AppSizes.fabRevealScroll` (32 dp). Covered by tests; re-shot as `v1-home-footer-*` and `v1-home-fab-reextended-light`.
2. **On expanded width the bar title sat at the window edge** while the list was centered. The bar's title spacing and trailing gap now add the same side inset. Covered by a test at 320 and 1280 wide; re-shot as `v1-home-*-expanded-*`.
3. A capture artifact, not an app issue: adb key events make Gboard show its hardware-keyboard toolbar over dialogs. The rename shots were taken after Back hid it; the dialog and its focus were unchanged.

## Specimen defects (visual/specimen-1.md)
1. Elevation tiles now go up in tone (surface, Low, Container, High), with a shadow only on the higher levels: `b-specimen-space-*`.
2. toast-live at text200 was caught mid-fade. It is now re-shot after the enter animation: `b-specimen-toast-live-text200`. The toast floats over the page by design.
3. The error toast was taller than the others. With the ink toast every toast has the same 56 dp minimum height, with or without an action (tested): `b-specimen-feedback-*`.
4. The dark error toast was too loud. It is now the ink toast with a tinted error surface and status shown by icon color only (owner's decision, with AA contrast tests): `b-specimen-feedback-dark`.
5. Loading buttons looked empty. The spinner now has a 30% track and a 2.5 stroke: `b-specimen-buttons-*`.
6. The outline swatch label was about 4.4:1. Outline is now shown as a chip on a light tile with ink text: `b-specimen-color-*`.

## Known, accepted
- **Dialog padding at text200:** Material's `AlertDialog` reduces its own padding as text grows (`v1-home-delete-confirm-text200`). This is framework behavior that gives the text room; nothing is clipped.
- **FAB over content at rest:** at rest the FAB covers part of the last visible row's date. The list has 88 dp clearance at the bottom, so every row can be scrolled clear (standard M3).
- **A row menu reopened in a new variant:** the popup keeps the position it had when it opened. The text200 menu was opened at text200.
- **"Gym schedue" in some shots:** a real rename made by an adb key event during capture. It was renamed back through the API before the expanded shots.
- **The Android launch screen** (white with the Flutter logo) comes before Splash. It is the platform's default launch theme and app icon, which this job does not change (polish pass, 002 #18).

## The 6 screen questions
**Home**
1. **Purpose:** find, start and manage your conversations.
2. **Noticed first:** the serif "Conversations", then the newest titles under "Today".
3. **Primary action:** "New chat". It is the FAB, or the filled button in the empty state.
4. **Easy to understand:** one line per conversation; quiet recency headers; time for today and yesterday, a short date otherwise; no icons to decode.
5. **Minimal friction:**
   - one tap creates a chat at the top;
   - rename and delete are one menu away, or a long-press or swipe, or the screen-reader actions;
   - pages load before the end is reached.
6. **When something goes wrong:**
   - a first-load failure shows the error state with Retry;
   - a failed page keeps the rows, with Retry inline;
   - a failed refresh or mutation keeps or restores the rows and shows an error toast with Retry;
   - a 404 shows "already deleted";
   - bad titles are rejected inline before any request.

**Splash**
1. **Purpose:** check the server, then restore the session.
2. **Noticed first:** the "Voxa" wordmark.
3. **Primary action:** none while connecting. Retry on failure.
4. **Easy to understand:** "Connecting…" or a plain failure line.
5. **Minimal friction:** it moves on by itself as soon as the state is known.
6. **When something goes wrong:** the icon, "Couldn't connect to Voxa", the app's message, and Retry. No raw exception text.

**Login / Register** (unchanged since stage 2 apart from tokens)
1. **Purpose:** sign in, or create an account.
2. **Noticed first:** the wordmark and the "Log in to your account" / "Create your account" heading.
3. **Primary action:** the full-width "Log in" / "Create account".
4. **Easy to understand:** labelled fields and password rules as helper text.
5. **Minimal friction:** two or three fields, a show-password toggle, and a link to the other screen.
6. **When something goes wrong:** field errors inline and a form error banner (stage 2 behavior, unchanged).

# Visual loop iteration 1 fixes (visual/iter-1.md), shots `v2-…`

| # | Defect | Fix | Image |
|---|---|---|---|
| 1 | footer-loading dark/text200 showed the error footer | Recaptured with page 2 held by the proxy (`hang-more`); the app restarts per variant so the held request never times out. No code change. | v2-home-footer-loading-{light,dark,text200} |
| 2 | FAB in the window corner over the centered column at expanded width | FAB gets the bar's side inset (`_ReadableWidth.insetOf`), so it sits 16 dp in from the column edge, as on a phone. Test: "the FAB keeps to the column edge" at 320 and 1280 wide. It still floats over the trailing edge of the row beneath it while scrolling (standard M3, 88 dp end clearance), as on compact. | v2-home-loaded-expanded-{light,dark} |
| 3 | Dialog inset shrinks at 200% text | Material scales AlertDialog padding down even when set explicitly, so the 24 dp title/content padding now lives in our own widgets (Material's is zero). Test: insets are 24 dp at x1.0 and x2.0. | v2-home-rename-error-*, v2-home-delete-confirm-* |
| 4 | Splash error off-system | `StateView.error` (serif heading, 40 dp icon, tonal Retry with icon); body "Check your connection and try again." for network errors, so it no longer repeats the title. | v2-splash-error-{light,dark} |
| 5 | Button icons don't scale | `scaledIconSize`: icon follows the text scale from 20 dp, capped at 32 dp (`AppSizes.iconMaxScaled`); the FAB "+" too. Test: 20 / 26 / 32 dp at x1.0 / x1.3 / x2.0. | v2-home-footer-error-text200, v2-home-error-text200 |
| 6 | Splash page spinner | Themed spinner (primary on a 30% track, 2.5 dp stroke) at state-icon size. | v2-splash-connecting-{light,dark} |

# Visual loop iteration 2, item 7

| # | Defect | Fix | Image |
|---|---|---|---|
| 7 | v1 empty-text200 predates the icon fix (tiny "+") | Recaptured; no code change. The filled "New chat" "+" is now 32 dp next to the 200% label. The empty list comes from the capture proxy's new `empty-list` mode, which answers the first page with no items and no next page, like a new account's (capture-fault-proxy.py). | v2-home-empty-text200 |

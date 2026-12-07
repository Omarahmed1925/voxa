VISUAL: FIX

Score: 88/100 (threshold 90, design-foundation). 1 blocking finding (missing required shots).
Images opened (76): v1 Home 47 (loaded/empty/skeleton/error/footer-loading/footer-error/footer-end/row-menu/rename-error/delete-confirm/toast x light,dark,text200; loaded-expanded light+dark, footer-end-expanded-light, fab-reextended-light, toast-renamed-light); v1 Splash 4, Login 2, Register 2; b-specimen 21 (color, space, buttons, feedback, toast-live, toast-replaced, states x light,dark,text200).
Specimen-1 defects: #1 elevation tone steps fixed (b-specimen-space-light/dark). #2 fixed (toast-live-text200 is fully opaque). #3 fixed (feedback-light: all toasts are the same height, with or without Retry). #4 fixed (feedback-light: the error toast is a subtle wine tint). #5 fixed (buttons-*: the ring now has a track). #6 fixed (color-light: outline is shown as a chip).
Owner decisions are all visible: a neutral ink toast on the inverse surface, with status shown by icon color, one at a time (toast-replaced-*). The empty state has a filled "New chat" and no FAB. The quiet "No more conversations" marker is there. Serif is used only for titles, dialog titles and empty/error headings. The empty state uses the waveform icon. Login and Register pick up the theme cleanly in light and dark.

| Area | Score | Evidence |
|---|---|---|
| Distinctiveness | 19/20 | loaded-light: the serif title and typography-led rows, no cards; reads as its own app |
| Hierarchy & type | 14/15 | Splash error uses a sans titleMedium heading, while every other state heading is serif (#3) |
| Color & both themes | 14/15 | dark is designed, not inverted; the error tint is subtle |
| Spacing & rhythm | 9/10 | 56 dp rows; the header and row inset is consistent; expanded width centers the 680 dp column |
| Components & states | 15/20 | footer-loading is missing in dark and text200 (#1); the FAB covers content (#2); Splash doesn't use AppStateView (#3) |
| Large text | 8/10 | rows stack the date under the title; no clipping; the dialog inset shrinks (#4); button icons don't scale (#5) |
| Restraint | 9/10 | shadows appear only on floating layers |

### Blocking
1. **Required shots missing: footer-loading in dark and text200.** v1-home-footer-loading-dark.jpg and v1-home-footer-loading-text200.jpg both show the *error* footer ("Couldn't load more conversations" + Retry), the same content as the footer-error shots. Only the light variant shows the 2 skeleton rows. Fix: hold page 2 with the proxy again and recapture both variants. No code change is needed.

### Non-blocking (builder's known items + new)
2. **The FAB covers the date and menu of the last visible row** (loaded-light: "Car insurance options" date; loaded-expanded-light/dark: the "Dec 1" date is cut through and the kebab is half hidden). At compact width the 88 dp clearance makes this standard M3, so it isn't blocking. At expanded width it looks like a bug, because the FAB sits in the window corner but overlaps the centered column. Fix in home_screen.dart (~:336-343): on expanded width, place the FAB at the right edge of the content column (same side inset as the bar), or put it in the bar's trailing area.
3. **The Splash error view is off-system** (splash-error-light/dark). It has a small 24 dp icon, a sans heading, a filled Retry (where Home uses tonal Retry with an icon), an orphaned "again." and copy that repeats the heading ("Can't connect…"). Fix: splash_screen.dart:76-105. Replace it with the shared AppStateView (error variant, the same one Home uses) and shorten the body to "Check your connection and try again."
4. **Dialog inset at 200% text** (delete-confirm-text200, rename-error-text200). AlertDialog's own padding drops to ~12 dp, so the body runs almost to the edge. Nothing is clipped, so this isn't blocking, but it's cramped. Fix in widgets/app_dialog.dart:141: set explicit `contentPadding`/`titlePadding`/`actionsPadding` from AppSpacing (24 dp) so they don't scale down.
5. **Button and footer icons don't scale with the text at 200%** (error-text200 and footer-error-text200: a tiny Retry icon next to a huge label; empty-text200: a tiny "+"). Fix in app_button.dart: size the icon from the label's scaled font size, e.g. `MediaQuery.textScalerOf(context).scale(20)` clamped to 32.
6. **Splash connecting uses a page spinner** (splash-connecting-*). This is acceptable for a pre-auth health check with no content shape. Keep it, but swap `CircularProgressIndicator()` at splash_screen.dart:67 for the themed AppButton spinner style (with track) so it matches.

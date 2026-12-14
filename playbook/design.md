# Design playbook: how Voxa's UI was designed and verified

This file has two parts. The design system Voxa shipped (the source of truth stays
`mobile/DESIGN_SYSTEM.md`, which the owner approved on 2026-12-06), and the design *process* lessons
from 10 jobs, for the next app. Method references: `.claude/skills/flutter/ui-system.md` and
`visual-review.md`.

---

## Part A: the Voxa design system in one page

### Identity: "spoken ink"
The app turns speech into words you can come back to, so it reads like a well-set transcript page.
It uses warm paper, near-black ink, and **one ultramarine accent** that marks only what you can act on.
- **Typography carries the personality.** An editorial serif (Instrument Serif) for screen titles,
  dialog titles and empty-state lines only, never below 24. A clean grotesk (Instrument Sans) for
  everything that works: rows, labels, buttons, body text.
- **Tone, not decoration.** No card per row, no gradients, no decorative icons. Borders only on input
  fields. A shadow only on surfaces that float (toast, menu, FAB). Rows are separated by space.
- **Calm states.** Skeletons for loading. Empty and error states have one icon, one serif line and
  one next step. Copy is in sentence case, with no exclamation marks and no "we".

### Color
| Role | Light | Dark |
|---|---|---|
| surface (paper / graphite) | `#F8F6F1` | `#141311` |
| onSurface (ink) | `#1B1A17` | `#ECE8E1` |
| onSurfaceVariant (secondary text) | `#59554E` | `#B7B1A7` |
| primary (accent) / onPrimary | `#2B35C8` / `#FFFFFF` | `#B4B9FF` / `#151A63` |
| primaryContainer (selection) | `#E1E2FB` | `#2C34A6` |
| error / errorContainer | `#B3261E` / `#F9DEDA` | `#FFB4AB` / `#93000A` |

- Layered surfaces use the M3 `surfaceContainer*` roles. Never use ad-hoc greys.
- **The dark theme is designed, not inverted:** graphite instead of inverted paper, a lighter
  periwinkle accent with dark text on it, and lower-chroma containers.
- `StatusColors` (success, info, warning, danger) each have color, onColor, container and onContainer.
  `ToastColors` style the "ink" toast on `inverseSurface`.
- **Contrast is enforced by a test:** AA (4.5:1) for every text pair, 3:1 for icons and field borders,
  in both themes and on both toast surfaces.

### Type scale (TextTheme roles only)
- Display 56/44/36 and headline 32/28/24 use the serif at 400. The app-bar title is headlineSmall.
- Title 20/16/14 at 600, body 16/14/12 at 400, and label 14/12/11 at 600/500/500 use the sans.
- No light weights. A variant is `role.copyWith(color: …)`, never a new `TextStyle`.

### Space, shape, elevation, motion
- **Spacing** on a 4dp grid: 4, 8, 12, 16, 24, 32, 48. Screen inset is 16 on lists and 24 on forms.
- **Radius:** 8 for small pieces, **12 for buttons, fields, toasts and menus**, 16 for dialogs and the
  FAB, 28 for sheets. Rows have no radius.
- **Elevation:** 0 / 1 (FAB) / 3 (toasts, menus) / 6. Dialogs are flat on `surfaceContainerHigh`
  over a 32% scrim. No surface tint.
- **Sizes:** touch target ≥ 48, button 48 high, row ≥ 56, content max width 680, form max 480,
  toast max 480 and min 56.
- **Motion:** 150 / 250 / 400 ms with M3 easing. A 200 ms loading delay, a 1.6 s shimmer, and a
  toast dwell of 4 s (7 s with an action). One shared-axis page transition, one fade for state
  changes, no staggered entrances. Haptics only on destructive confirm. With reduced motion,
  everything resolves to zero or a plain fade.
- **Icons:** Material Outlined only, 24dp (20 in buttons), never decorative. The empty-state mark
  is a waveform (`graphic_eq_outlined`).

### Components (`lib/widgets/`)
- **`AppButton`** has primary (filled accent), secondary (neutral tonal), tertiary (text) and
  destructive variants. While loading it keeps its width and shows a spinner inside.
- **`AppToast`**:
  - one neutral ink toast at the top, below the safe area;
  - status shows only by icon color, and errors get a tinted surface;
  - the same height with or without an action, and only one toast at a time;
  - swipe up to dismiss;
  - at 1.3× text and above, the action moves under the message.
- **`AppDialog`** (confirm, destructive, input) uses a serif title and one message. "Cancel" is
  leading, and the trailing action is a specific verb ("Delete", not "OK"). Input dialogs validate
  on submit, then live.
- **`AppListRow`** is a one-line title with muted meta on the trailing side and an optional
  "More options". At ≥ 1.3× text the meta stacks under the title.
- **Skeletons** (`AppSkeleton`) have the same anatomy as the real rows.
- **`StateView.empty/.error`, `AsyncStateSwitcher`, `PaginatedListFooter`** design every
  non-happy path.
- **Voice:** `MicButton` shares the composer's 56dp action slot with Send (the mic while the field
  is empty, Send once there is text). A ring pulses to 68dp while listening. `VoiceStatusPanel`
  shows the live transcript (4 lines, then it scrolls).

### Navigation
- Home is one list with an extended "New chat" FAB that shrinks on scroll. While the list is empty,
  the FAB is hidden and the empty state's filled "New chat" is the only action, so there is never
  a duplicate.
- Account actions live in the app bar's account menu.
- Row actions are reachable three ways: touch-and-hold, a visible "More options" button and
  semantics actions. Swipe is only a shortcut that opens the delete confirmation.

---

## Part B: design process lessons (use these on the next app)

### 1. Gate the direction before building screens (job 003)
Job 003 started as "use the existing theme" and was re-specced mid-build into a design-foundation job.
What then worked:
1. A **design-researcher** collects references: comparable apps, platform guidance, patterns.
2. A **direction document** with 2–3 options: accent, type pairing, toast style, empty-state approach.
   **The owner picks.** Record the decisions at the top of `DESIGN_SYSTEM.md`.
3. A **specimen screen** (`lib/dev/main_specimen.dart`, a separate entry point that is never
   routed) shows every component in every state, light and dark, at 1× and 2× text. The owner
   reviews it before any feature screen is built.
4. Only then are feature screens built on the tokens. After this gate, no later job (004–010)
   needed design rework.

Changes to `DESIGN_SYSTEM.md` after approval go back to the owner. Builders write *proposals*
instead of editing the file. Jobs 005–010 queued proposals for the mic, the voice panel, the
streaming caret and report states.

### 2. Every screen answers the 6 questions
1. What is the purpose of this screen?
2. What should the user notice first?
3. What is the primary action?
4. Is the information easy to understand?
5. Can the user finish the task with minimal friction?
6. What happens when something goes wrong?

The builder writes the answers in `evidence/README.md`, and reviewers check them against the
screenshots.

### 3. Verify with real pixels: the visual loop
- **Required shots per changed screen:** light, dark and 200% text, plus every state (loading,
  empty, error, partial, success) and compact vs expanded width where layout changes.
- **An independent reviewer-ui scores** out of 100: hierarchy, typography, color, spacing,
  components, usability, accessibility, responsiveness, originality and polish, 10 points each.
  PASS needs ≥ 85 in development and ≥ 90 for release. Voxa scored 88–93, and 91–92 at release.
- **These force CHANGES whatever the score:** an AA contrast failure, overflow, a missing state, a
  page-level spinner, a raw SnackBar, a hard-coded value, or no screenshots.
- **What the loop caught that code review didn't:**
  - an error footer showing where loading should be;
  - the FAB covering centered content at expanded width;
  - a dialog inset shrinking at 200% text;
  - icons not scaling;
  - a 200% text wrap on Create account (job 010).
- **Each screenshot must show the state its filename claims.** Recapture shots that predate a fix.
  Stale shots survived into review in job 003.

### 4. Recurring design defects to design out up front
| Defect | Jobs | Rule |
|---|---|---|
| FAB or banner covering list content | 003, 008 | List bottom padding = FAB or banner height + margin, at every width and text scale |
| Top toast covering content at 200% text | 005 | Toast max height and position checked in the text-200 shot |
| Low-contrast secondary text (countdowns, meta) | 006 | Secondary text still needs 4.5:1. The contrast test covers it |
| Motion literals (`Curves.easeOutCubic`, `Duration(...)`) | 004 | Only `AppMotion` tokens; grep for literals in `presentation/` |
| Pre-system widgets left behind (`SubmitButton`, `TextStyle` literal) | 002, 003 | Migrate when touched; list the leftovers in `DESIGN_SYSTEM.md` |
| Long emails and titles overflowing | 008 | Breakable text helper (`breakable_email.dart`); test at 320dp and 2× text |
| Developer copy in errors ("Check that the backend is running") | 002 | Human copy, one next step, never status codes |

### 5. The owner's anti-generic rules
**Avoid:** excessive gradients, random colors, rounded cards everywhere, cards in cards, unnecessary
borders and shadows, random spacing, mixed typography, generic dashboard layouts, pill overload,
decorative icons, excessive animation, misalignment, filler text, placeholder content, clutter.

**Prioritize:** strong hierarchy, intentional whitespace, professional typography, consistent
alignment, purposeful color, clear information architecture, a distinctive identity, the right
density, natural interactions, polished micro-interactions.

Minimal does not mean empty. Don't copy another app; give each app its own identity document.

### 6. Accessibility is a design input, not a QA pass
- 48dp targets, AA contrast in both themes (asserted by a test), and 200% text without overflow
  (widget tests at 320 and 1280 dp, text 1.0 and 2.0, light and dark).
- Status is never shown by color alone: every status has an icon and text.
- Announcements: polite for success, assertive for errors. Reduced motion honored everywhere.
- Every row action has a visible button and a semantics action, not only a gesture.

### 7. Store-facing design items (release job 010)
- A **persistent in-app privacy-policy link** (Profile and Create account), not only on a one-time
  consent screen. This was the release's only HIGH finding.
- An **AI consent screen** that names the provider and says what is sent, shown before any AI
  request.
- A **Report** action on AI-generated content that also hides it, with a quiet "reported" notice.
- A release-config error screen styled like the app (theming it is a follow-up).

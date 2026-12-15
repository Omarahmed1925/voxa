# Design playbook

A reusable method for designing and verifying mobile app UI. Each project defines its own
*identity* in a per-app `DESIGN_SYSTEM.md`. This file covers the structure that document needs,
the rules every app follows, and the process that keeps design rework near zero.

---

## 1. Process

### 1.1 Gate the direction before building screens
1. **Research:** comparable apps, platform guidance (Material 3, HIG) and patterns for the app's
   core task.
2. **Direction document:** 2–3 options covering accent color, type pairing, feedback (toast) style,
   empty-state approach and density. **The owner picks.** Record the decisions, with the date, at
   the top of `DESIGN_SYSTEM.md`.
3. **Specimen screen:** a separate development entry point, never routed in the real app, showing
   every component in every state, in light and dark, at 1× and 2× text. The owner reviews it
   before any feature screen is built.
4. **Build feature screens only on the tokens.**

Skipping this gate leads to mid-build re-specs. With it in place, later feature jobs needed no
design rework. After approval, builders don't change `DESIGN_SYSTEM.md` themselves: they write
*proposals*, and the owner approves them.

### 1.2 Every screen answers six questions
1. What is the purpose of this screen?
2. What should the user notice first?
3. What is the primary action?
4. Is the information easy to understand?
5. Can the user finish the task with minimal friction?
6. What happens when something goes wrong?

Write the answers next to the screenshots; reviewers check them.

### 1.3 Verify with real pixels (the visual loop)
- **Shots per changed screen:**
  - light, dark and 200% text;
  - every state: loading, empty, error, partial, success;
  - compact and expanded width when the layout changes.
- **An independent reviewer scores** the shots (rubric below), then the builder fixes, recaptures
  and repeats, up to 4 iterations. UI is never approved from source code alone.
- **Each shot must show what its filename claims.** Recapture anything that predates a fix.

### 1.4 Scoring rubric (out of 100, 10 points per area)
Visual hierarchy · Typography · Color consistency · Spacing and alignment · Component quality ·
Usability · Accessibility · Responsiveness · Visual originality · Overall polish.

- PASS needs ≥ 85 during development and ≥ 90 at release. A development pass below 90 lists what
  would reach 90.
- **Any of these forces CHANGES regardless of score:**
  - an AA contrast failure;
  - overflow or clipped text;
  - a missing designed state;
  - a page-level spinner;
  - a raw default SnackBar;
  - a hard-coded color, size or duration;
  - no real screenshots.
- Justify each score with evidence (a screenshot name or `file:line`). Never inflate a score to
  finish.

## 2. Principles

1. **Tokens, not values.** Every color, text style, space, radius, elevation and duration comes
   from the theme.
2. **Every state is designed.** Loading, empty, error, partial and success each have a deliberate
   look.
3. **One primary action per screen,** obvious within one second.
4. **Feedback for every action:** pressed, in progress, success, failure, recovery.
5. **Motion explains, never decorates.** It is short and consistent, never blocks input, and is
   reduced on request.
6. **Accessible by construction:** 48dp targets, semantics, AA contrast, 200% text, a designed dark
   theme.
7. **Verified with real pixels.**

### Anti-generic rules
**Avoid:** excessive gradients, random colors, rounded cards everywhere, cards inside cards,
unnecessary borders and shadows, random spacing, inconsistent typography, generic dashboard layouts,
pill overload, decorative icons, excessive animation, misalignment, filler text, placeholder
content, clutter.

**Prioritize:** strong hierarchy, intentional whitespace, professional typography, consistent
alignment, purposeful color, clear information architecture, a distinctive identity, appropriate
density, natural interactions, polished micro-interactions.

Minimal does not mean empty. Don't copy another app: derive the identity from what the app *does*.

## 3. What a `DESIGN_SYSTEM.md` must define

| Section | Contents |
|---|---|
| Identity | A 2–4 word concept tied to the product's job, the personality, and what typography, color and surfaces each do |
| Color | Every M3 scheme role for light **and** dark (dark designed separately, not inverted), status colors (success, info, warning, danger with container variants), feedback surface colors. A contrast test asserts AA for all text pairs and 3:1 for icons and borders |
| Typography | Families (bundled, licences registered), and size/line/weight per M3 role. Rules for where the display face may appear and its minimum size |
| Space | A 4dp scale (4, 8, 12, 16, 24, 32, 48) and screen insets for lists vs forms |
| Shape | A radius scale and which components use each step |
| Elevation | Which surfaces float (only those get shadows) and the dialog scrim |
| Sizes | Touch target ≥ 48, button height, row minimum height, max content width (~680), max form width (~480) |
| Breakpoints | compact < 600, medium 600–839, expanded ≥ 840 |
| Icons | One family, one style, sizes, "never decorative" |
| Motion | Short/medium/long durations, enter/exit/standard curves, loading delay, shimmer cycle, toast dwell, reduced-motion behaviour |
| Components | Each shared widget: look, states, behaviour at large text, accessibility, specimen shot names |
| Navigation | Primary navigation pattern, where the main action lives, how row actions are reached |
| Accessibility | The app's specific commitments, and the tests that enforce them |
| Packages | Each UI package: why it's needed, its publisher, its transitive dependencies |
| Owner decisions | Dated, with the option chosen |

## 4. Component rules that held up

- **Buttons:** primary (filled accent), secondary (tonal neutral), tertiary (text), destructive
  (error). Loading keeps the width and shows an in-button spinner that reads "In progress" to
  screen readers.
- **Toast:** one custom component; there is never a default SnackBar.
  - only one toast at a time; a new one replaces the current one;
  - the same height with or without an action; status shows by icon color, not by the surface;
  - swipe to dismiss; longer dwell when it has an action;
  - announced to screen readers;
  - at large text, the action stacks under the message.
- **Dialogs:**
  - the title states the decision;
  - one message;
  - a leading "Cancel" and a trailing specific verb ("Delete", never "OK");
  - input dialogs validate on submit, then live.
- **List rows:** no card per row and no dividers by default; spacing separates rows. Trailing meta
  stacks under the title at large text. Every row action is reachable by a visible button and a
  semantics action, not only by a gesture.
- **Loading:** skeletons with the same anatomy as the real content, after a short delay (about
  200 ms) so fast loads never flash.
- **Empty and error states:** one icon, one line, one next action (Retry for errors). The copy is
  human: no status codes, no "backend".
- **Pagination footer:** loading shows skeleton rows, an error shows a muted line plus Retry, and
  the end shows nothing or a quiet marker.
- **Primary action placement:** never two of the same action on screen. If the empty state has a
  "Create" button, hide the FAB.

## 5. Recurring defects to design out up front

| Defect | Rule |
|---|---|
| A FAB, banner or composer covering list content | Bottom padding = overlay height + margin, at every width and text scale |
| A top toast covering content at large text | Check the toast's height and position in the 200%-text shot |
| Low-contrast secondary text (timestamps, countdowns, hints) | Secondary text still needs 4.5:1; the contrast test covers it |
| Motion literals (`Curves.x`, `Duration(...)`) in screens | Only motion tokens; grep for literals in the presentation layer |
| Widgets from before the design system lingering | Migrate them when touched, and list the leftovers in `DESIGN_SYSTEM.md` |
| Long emails, titles and names overflowing | Breakable text plus tests at 320dp and 2× text |
| Developer copy in errors | Human copy with one next step |
| A dialog inset collapsing at large text | Fixed min/max dialog widths; test at 2× text |
| An overlay at expanded widths not following centered content | Position overlays relative to the content column |

## 6. Accessibility checklist

- Targets of at least 48dp. AA contrast in both themes, asserted by a test.
- 200% text without overflow, covered by widget tests at 320 and 1280 dp, text 1.0 and 2.0, light
  and dark.
- Never color alone: every status has an icon and text.
- Announcements: polite for success, assertive for errors.
- Reduced motion: durations go to zero, shimmer becomes a solid tone, and transitions become a fade.
- Every gesture has a visible or semantics alternative.

## 7. Animated splash / brand intro

A short brand animation can carry the identity in the first two seconds, but only if it never costs the
user time and never fights the platform's own launch screen.

**Concept**
- Derive it from what the app *does*, not from the logo alone. Tell one tiny story in 3–4 phases (for
  example, for a voice app: a dot that pulses like a mic going live, then a waveform, then an ink
  stroke, then the wordmark, i.e. "speech becomes words").
- Calm, not gimmicky: one accent color, the brand typeface, no particles or bounces, no sound.
- **2–2.5 s total, with a short hold on the final frame.** Longer feels like an ad, and both stores
  frown on splash screens that look like adverts.

**Timeline as a spec**
- Write the timeline as a table: phase, start and end in ms, curve, what draws it. Overlap the phases
  slightly so the motion flows.
- Keep it deterministic: seeded "random" amplitudes and fixed constants, so every frame can be
  reproduced for screenshots and tests.
- Use only the motion tokens. Any new curve is a design-system proposal.

**Never slow the app down**
- Startup work (session check, config) runs in parallel. Leave the splash at
  **max(animation end, ready)**.
- **Ready late:** hold the final frame calmly, with no spinner and no "Connecting…" text.
- **Error:** fast-forward to the final frame, then show the error and Retry state.
- **Tap:** skip to the final frame. It never navigates on its own.
- **Reduced motion:** a static final frame, then hand off as soon as the app is ready.
- Same-process rebuilds and warm starts get a short fade, not the full animation.

**Continuity with the native launch screen**
- The native launch screen (Android launch theme and the Android 12+ SplashScreen API, iOS
  LaunchScreen storyboard) must look like the animation's first frame: same background color, same
  mark at the same position and size, in light and dark. No white or black flash, no jump.
- On Android 12+ the system splash can cover the first frames, so the opening phases never show.
  Remove it explicitly, without the default exit animation, and start the brand animation only once
  it's gone. Cap that wait (about 1.5 s) so a missing signal never hangs the app.
- The native colors must equal the theme tokens, checked by a test.

**Verify like video**
- Capture the key frames (one per phase) in light and dark, plus a frame sequence or screen
  recording, plus native launch → first frame pairs. Use a debug-only time-scale or frame-step hook
  that release builds never include.
- Check smoothness on a real phone. Emulator GPUs often blow the frame budget even when the code
  is cheap.

## 8. Store-facing design items (before the first release)

- A **persistent privacy-policy link** in the app (settings or profile, and the sign-up screen),
  not only on a one-time screen.
- **Account deletion** reachable in the app whenever accounts exist.
- A **consent screen** before the first use of AI or other third-party data processing. It names
  the provider and says what is sent.
- A **Report** action on AI-generated or user-generated content that also hides it, with a quiet
  "reported" notice.
- A **permission rationale** before every system permission prompt, and a path to Settings when
  the permission is permanently denied.
- A **config-error screen** styled like the app, for builds with missing configuration.

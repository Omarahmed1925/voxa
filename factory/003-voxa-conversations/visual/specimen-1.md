VISUAL: PASS

Score: 91/100 (threshold 90, design-foundation). No blocking finding.
Images opened (36/36): a-specimen-{type,color,color-status,space,buttons,dialogs,dialogs-input,dialog-live,feedback,toast-live,lists,states}-{light,dark,text200}.png

| Area | Score | Evidence |
|---|---|---|
| Distinctiveness / anti-generic | 19/20 | type-*: serif voice vs grotesk work is a real identity; no gradients, no per-row cards, borders only on fields |
| Hierarchy & type scale | 14/15 | type-light: clean steps 56/36/28/24 → sans 20/16/14/12 |
| Color & both themes | 13/15 | color-dark: dark is designed, not inverted; dark error toast loud (#4) |
| Spacing & rhythm | 9/10 | lists-light: 56 dp rows, quiet headers, aligned dates/skeletons |
| Components & states | 18/20 | all states present: toast x4, destructive + inline-error dialogs, skeleton, footer load/error/end, empty, error |
| Large text | 9/10 | lists-text200 stacks date under title; dialogs-input-text200 stacks actions; no clipping |
| Restraint (shadow/decoration) | 9/10 | shadows only on toasts/FAB/dialog; elevation tiles miss the "tone first" claim (#1) |

### Defects (all 🟡 non-blocking)
1. **Elevation specimen shows shadow only, no tone** — space-dark.png: level0–3 are identical tone, barely distinguishable; contradicts "tone first". dev/design_specimen_screen.dart:431 passes `s.surfaceContainerLow` to every tile. Fix: map level0..3 → surface, surfaceContainerLow, surfaceContainer, surfaceContainerHigh.
2. **toast-live-text200 captured mid-fade** — the "Feedback / 6 of 7" header shows through the success toast (FadeTransition, widgets/app_toast.dart:250). Not a code bug, but the large-text live toast is unverified. Fix: recapture after the 250 ms enter animation.
3. **Error toast is taller than the others** — feedback-light.png: Retry toast ~63 dp vs ~42 dp for plain toasts; the TextButton's 48 dp min height inflates the card. Fix in ToastCard (widgets/app_toast.dart): shrinkWrap/compact visual density for the action, or give all toasts the same min height.
4. **Dark danger toast too loud for the calm direction** — feedback-dark.png / toast-live-dark.png: saturated #93000A block outshouts the whole screen (warning #4F3505 is fine). Fix in core/theme/status_colors.dart: a desaturated deep red (about #5C1A17) with the same on-color, re-run the contrast test.
5. **Loading buttons read as empty** — buttons-light/dark/text200.png: every loading button shows only a 2–3 px arc sliver. Even allowing for animation, the indicator is too faint at 48 dp. Fix in widgets/app_button.dart (~:156): a larger indicator (20 dp, stroke 2.5) or keep the label dimmed beside the spinner.
6. **Specimen label contrast** — color-light.png: the white "outline" label on #7B766F is about 4.4:1. Specimen-only. Use onSurface ink for swatches lighter than mid-grey.

### Advice on the owner's open choices (direction.md)
- 1/2: Keep ultramarine; it is the one thing that is not brown, so the accent stays meaningful. Keep the serif to titles and the empty state, and add the Home wordmark only if the app bar has nothing else in serif.
- 3/4: Use a tonal empty-state button next to the FAB (states-light shows it balanced). Keep the quiet "No more conversations" marker; it reassures without decoration.
- 5/6: Defer the illustration (the waveform icon is on-brand and cheap). Soften the dark error and warning toasts (see #4).

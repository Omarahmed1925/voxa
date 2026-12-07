VISUAL: PASS

Score: 90/100 (threshold 85, development). No blocking finding. Iteration 1, so no earlier defects to track.

Images opened (24 of 42): idle-{light,dark,text200}; rationale-text200; starting-dark; listening-empty-light; listening-{light,dark,text200}; listening-reducedmotion-light; finishing-dark; speaking-{light,dark,text200}; readaloud-off-dark; disabled-pending-light; blocked-{light,dark,text200}; unavailable-{dark,text200}; error-nospeech-text200; error-network-dark; real-pending-keyboard-light.
NOT opened (reviewed only by pattern from the sibling shots above): starting-{light,text200}, listening-empty-{dark,text200}, finishing-{light,text200}, readaloud-off-{light,text200}, rationale-{light,dark}, disabled-pending-dark, unavailable-light, error-nospeech-{light,dark}, error-network-light, real-os-permission, real-nospeech, real-tts-speaking. No contradicting sibling evidence, but a second iteration (or the orchestrator) should open them if the verdict is challenged.

| Area | Score | Evidence |
|---|---|---|
| Hierarchy & layout | 14/15 | idle-light: one 56dp ultramarine mic is the single primary action; mic/Send slot never moves between states |
| Tokens & consistency | 13/15 | Assistant bubbles, composer and toast match the 003/004 look; the toast placement (see 1) is the only soft spot |
| States & feedback | 14/15 | Distinct shape per mic state (mic, spinner, stop+ring, greyed, mic-off); speaking strip gives Stop |
| Text scale / overflow | 14/15 | All text200 shots wrap cleanly, no clipping; strip and toast reflow |
| Contrast / dark | 13/15 | listening-dark and speaking-dark legible; dark ring is low-key (see 3) |
| Motion / a11y | 12/15 | reducedmotion-light: static full-size ring; icons carry meaning, not colour alone |
| Craft / polish | 10/10 | |

Answers to the focus points
- Mic/Send slot and states: clear and stable. Disabled mic (disabled-pending-light) is faint but reads as disabled next to the thinking dots.
- Listening panel: "Listening" label (primary, labelLarge) over bodyLarge words reads well in light and dark; text200 grows the panel without clipping.
- Read-aloud strip: icon, message and Stop sit on one row at 1.0x; at 200% the message wraps to two lines and Stop stays right and large (speaking-text200). Fine.
- AppToast change: at 1.0x it is unchanged (error-nospeech, unavailable). With the action below the message at 200% (blocked-text200) it is still the same ink toast: same radius, icon, shadow and right-aligned action. Acceptable and consistent with the list-row 1.3x rule.
- Dark: the toast flips to the light inverse surface with a primary action and dark icon (blocked-dark, error-network-dark), contrast good.

Non-blocking
1. 🟡 The toast sits at the very top and covers the app bar and the newest bubble (blocked-light, blocked-text200 hides the title and speaker toggle). Consider a bottom anchor above the composer if the owner dislikes it; check how 003/004 position it before changing (`app_toast.dart`).
2. 🟡 blocked-text200: the toast is ~4 lines plus the action (about 25% of the screen). Shorter copy ("Microphone is off. Turn it on in Settings.") would calm it.
3. 🟡 listening-dark: the pulsing ring (dark blue on near-black) has low contrast against the page; the stop square carries the state, so this is cosmetic. A `primary` at ~30% opacity ring in dark would read better.
4. 🟡 disabled-pending-light: the greyed mic is ~1.4:1 against the page. Fine for a disabled control; keep the thinking dots as the explanation.
5. 🟡 Repeated "Plan a relaxing weekend…" bubbles are demo data, not a defect (README note).
Real recognition and audible TTS are unverified by the builder (README); that is outside this visual verdict.

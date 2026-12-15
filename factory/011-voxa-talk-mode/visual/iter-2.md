VISUAL: PASS

Score: 88/100 (threshold 85, development)
Opened: v3-03-speaking-compact320-dark-200, v3-03-speaking-fold-light, v3-01-listening-fold-dark, v3-03-speaking-fold-dark-200, v3-01-listening-compact320-dark-200. Also read visual/iter-1.md and grepped talk/* for literals.
Not opened: other v3-* (compact320-light x2, fold-light listening, fold-dark speaking, fold-dark-200 listening), all 01-11 state shots, v1-*, v2-*. The error, limit, interrupted and unavailable states were not re-checked this iteration and rest on iter-1 plus the builder's evidence.

| Area | Score |
|---|---|
| Hierarchy & layout | 13/15 |
| Tokens & consistency | 14/15 |
| Typography | 13/15 |
| Color & contrast | 14/15 |
| States | 14/15 |
| Motion & feedback | 9/10 |
| Responsive / large text / a11y | 11/15 |

Previous defects
1. Clipped text at 320dp @200%: fixed. v3-03-speaking-compact320-dark-200.jpg now pins the "Voxa" label and fades the top edge. A faint glyph sliver is still visible under the label, but it reads as a deliberate fade.
2. Fold width: fixed. v3-03-speaking-fold-light.jpg and v3-01-listening-fold-dark.jpg show a centered ~380dp column, with the status line and transcript aligned to it.
3. Status hint wrapping: still present, as accepted. v3-01-listening-compact320-dark-200.jpg wraps "Speak when you're ready" onto two lines. The layout holds.
4. Label contrast: the "You" and "Voxa" labels look adequate in v3-03-speaking-fold-dark-200.jpg.

Blocking: none.

Non-blocking
🟡 Fade sliver at 320dp @200%: v3-03-speaking-compact320-dark-200.jpg still shows half-visible glyphs below the pinned "Voxa" label. Fix: make the fade band taller, or start the scroll clip a few dp lower.
🟡 Fold layout: v3-03-speaking-fold-light.jpg leaves a large empty gap between the status line and the transcript, and the column sits right of the back button. Acceptable. Optionally cap the height or anchor the status line above the transcript.
🟡 talk_parts.dart:739 uses `Duration(seconds: 1)` as a timer tick. It is not UI motion, but moving it to a named constant would be cleaner.

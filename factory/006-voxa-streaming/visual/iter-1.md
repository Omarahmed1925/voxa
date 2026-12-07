VISUAL: PASS

Score: 88/100 (threshold 85, development). No blocking finding.
Images opened (6): v1-assistant-streaming-light/dark/text200.jpg, v1-assistant-interrupted-light/dark.jpg, v1-assistant-busy-light.jpg

| Area | Score | Evidence |
|---|---|---|
| Hierarchy & layout | 14/15 | bubbles, error line and Discard/Retry read in clear order (interrupted-light) |
| Tokens/consistency | 13/15 | colours, radii and type match the existing chat; stream caret fits the palette |
| Typography | 9/10 | streaming-text200: wraps cleanly, no overflow or clipping |
| Colour & contrast | 13/15 | error red on cream and salmon on dark both look AA; busy "Try again in 11 s" is grey (see 2) |
| States | 18/20 | streaming, interrupted, busy and disabled mic all designed; text200 not shot for interrupted (see 3) |
| Motion/feedback | 9/10 | caret stays with the last word (streaming-light/dark) |
| Dark parity | 9/10 | streaming-dark and interrupted-dark match light |
| Accessibility/touch | 3/5 | see 1 and 2 |

Defects (all non-blocking, 🟡):
1. streaming-text200.jpg: the caret is a tall bar (about 85px, taller than the line) and sits detached after "comes from " with a visible gap. At 200% it looks like a stray input cursor. Likely the caret widget or inline span in the live-reply bubble (find with `grep -rn caret mobile/lib/**/presentation`). Fix: size the caret from the text style's line height (fontSize * height) and drop the leading space or gap.
2. busy-light.jpg: the "Try again in 11 s" countdown is disabled grey (~#8A8A8A on cream, about 3:1) but carries information. Fix: keep the label in onSurfaceVariant at full opacity and show only the icon or button as disabled, so the text reaches 4.5:1.
3. interrupted-*.jpg: the partial reply bubble looks identical to a saved reply. Only the error line below marks it as unsaved. Optional fix: a subtle treatment such as a dashed outline or reduced emphasis, tied to the build.md proposal for the "reply interrupted" state. Also confirm the 12sp error line plus Discard/Retry row at 200% text; interrupted-text200.jpg exists in evidence but was not opened, because of the 6-image cap.
4. streaming-dark.jpg: the caret is thin and pale lavender on dark grey, so it is only just visible. Fix: use the primary token at full opacity, same as light.

DESIGN_SYSTEM.md proposal (stream caret token, "reply interrupted" state): consistent with what I saw. It reuses the error colour, the text-button row and the bubble shape, and adds no new visual language.
